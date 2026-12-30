`timescale 1ns/1ps
// Simulation only. Use the unmodified cores, their instruction ports and
// local memory latency. Reserve the last 256 bytes of DMEM for the test port.
module coremark_tb #(
    parameter integer DIV_STEPS = 2
) (
    input logic clk, rst_n,
    input logic [31:0] hz, iterations, seed,
    output logic stopped, ebreak_stop,
    output logic [31:0] stop_pc,
    output logic timer_request, timer_retire, tx, exit_write,
    output logic [31:0] wdata,
    output logic retired,
    output logic [31:0] instr,
    output logic mdu_wait, mem_wait, load_wait, redirect
);
    logic [31:0] pc, code, addr, rdata;
    logic [3:0] lanes;
    logic [2:0] access_type;
    logic access;
    wire io = addr[31:8] == 24'h00017f;
    wire store = |lanes;
    assign timer_request = access && addr == 32'h17f00 && !store;
    assign tx = access && addr == 32'h17f10 && store;
    assign exit_write = access && addr == 32'h17f14 && store;

    logic [31:0] cycles, io_value;
    always_ff @(posedge clk)
        cycles <= rst_n ? cycles + 1 : 0;
    always_comb begin
        case (addr)
            32'h17f00: io_value = cycles;
            32'h17f04: io_value = hz;
            32'h17f08: io_value = iterations;
            32'h17f0c: io_value = seed;
            default:   io_value = 0;
        endcase
    end
    always @(posedge clk) begin
        if (rst_n && access && io) begin
            if (access_type != 3'b010 || addr[1:0] != 0 ||
                (store ? (lanes != 4'hf || !(tx || exit_write)) : addr > 32'h17f0c))
                $fatal(1, "Invalid benchmark port operation at %h", addr);
        end
    end

`ifdef SINGLE_CYCLE
    logic imem_error, dmem_error, ren, wen, fault;
    logic [3:0] reason;
    rv32im_core core (
        .clk(clk), .rst(!rst_n), .imem_addr(pc), .imem_rdata(code),
        .imem_access_fault(imem_error), .dmem_addr(addr), .dmem_ren(ren),
        .dmem_wen(wen), .dmem_wdata(wdata), .dmem_wstrb(lanes),
        .dmem_rdata(rdata), .dmem_access_fault(dmem_error),
        .halted(stopped), .fault(fault), .stop_reason(reason), .debug_pc(stop_pc),
        .commit_valid(), .commit_pc(), .commit_instr(), .commit_next_pc(),
        .commit_reg_write(), .commit_rd(), .commit_wdata()
    );
    instruction_memory #(.DEPTH_WORDS(8192), .INIT_FILE("imem.hex")) rom (
        .imem_addr(pc), .imem_rdata(code), .imem_access_fault(imem_error)
    );
    logic [31:0] ram_data;
    data_memory #(.BASE_ADDR(32'h10000), .DEPTH_WORDS(8192)) ram (
        .clk(clk), .dmem_addr(addr), .dmem_ren(ren && !io), .dmem_wen(wen && !io),
        .dmem_wdata(wdata), .dmem_wstrb(lanes), .dmem_rdata(ram_data),
        .dmem_access_fault(dmem_error)
    );
    initial $readmemh("dmem.hex", ram.mem);
    assign rdata = io ? io_value : ram_data;
    assign access = ren || wen;
    assign access_type = code[14:12];
    assign ebreak_stop = !fault && reason == core_status_pkg::STOP_EBREAK;
    // execute_en is the input to the registered commit_valid output.
    assign retired = core.execute_en;
    assign instr = code;
    assign timer_retire = timer_request;
    assign {mdu_wait,mem_wait,load_wait,redirect} = 4'b0;
`else
    import control_pkg::*;
    fault_t status;
    retire_t commit;
    assign stopped = status.fault;
    assign stop_pc = status.fault_pc;
    assign ebreak_stop = status.fault_cause == EBREAK;
    assign retired = commit.retire_valid;
    assign instr = commit.retire_instr;
    assign timer_retire = retired && commit.retire_mem_rmask == 4'hf &&
                          commit.retire_mem_addr == 32'h17f00;
    // Latch selection and timer on the accepted request, just like the RAM.
    logic [31:0] ram_data, io_q;
    logic io_selected;
    always_ff @(posedge clk) begin
        if (access) begin
            io_selected <= io;
            io_q <= io_value;
        end
    end
    assign rdata = io_selected ? io_q : ram_data;
    synchronous_data_memory #(.AW(13), .INIT_FILE("dmem.hex")) ram (
        .clk(clk), .en(access && !io), .word_addr(addr[14:2]),
        .wdata(wdata), .wstrb(lanes), .rdata(ram_data)
    );
`ifdef MULTI_CYCLE
    logic fetch;
    debug_t debug_info;
    rv32im_multicycle_core #(.ENABLE_M(1'b1)) core (
        .clk(clk), .rst_n(rst_n), .imem_en(fetch), .imem_addr(pc), .imem_rdata(code),
        .dmem_en(access), .dmem_addr(addr), .dmem_wdata(wdata), .dmem_wstrb(lanes),
        .dmem_rdata(rdata), .fault_info(status), .debug_info(debug_info), .retire(commit)
    );
    synchronous_instruction_memory #(.AW(13), .INIT_FILE("imem.hex")) rom (
        .clk(clk), .en(fetch), .word_addr(pc[14:2]), .rdata(code)
    );
    assign access_type = debug_info.debug_instr[14:12];
    assign mdu_wait = debug_info.debug_state == S_MDU_WAIT;
    assign mem_wait = debug_info.debug_state == S_MEM_RD_REQ ||
                      debug_info.debug_state == S_MEM_RD_CAPTURE;
    assign {load_wait,redirect} = 2'b0;
`else
    logic iv, ir, rv, rr, err, dv, dr, response, ready;
    rv32im_pipeline_core #(.ENABLE_M(1'b1), .DIV_STEPS(DIV_STEPS)) core (
        .clk(clk), .rst_n(rst_n),
        .imem_req_valid(iv), .imem_req_ready(ir), .imem_req_pc(pc),
        .imem_rsp_valid(rv), .imem_rsp_ready(rr), .imem_rsp_instr(code), .imem_rsp_error(err),
        .dmem_req_valid(dv), .dmem_req_ready(dr), .dmem_req_addr(addr),
        .dmem_req_wdata(wdata), .dmem_req_wstrb(lanes),
        .dmem_rsp_valid(response), .dmem_rsp_ready(ready), .dmem_rsp_rdata(rdata),
        .commit_ready(1'b1), .fault_info(status), .retire(commit)
    );
    instruction_memory_adapter #(.INIT_FILE("imem.hex")) rom (
        .clk(clk), .rst_n(rst_n), .req_valid(iv), .req_ready(ir), .req_pc(pc),
        .rsp_valid(rv), .rsp_ready(rr), .rsp_instr(code), .rsp_error(err)
    );
    // Same single outstanding response protocol as data_memory_adapter.
    logic occupied;
    assign dr = rst_n && (!occupied || ready);
    assign response = rst_n && occupied;
    assign access = dv && dr;
    always_ff @(posedge clk)
        if (!rst_n) occupied <= 0;
        else if (dr) occupied <= dv;
    assign access_type = core.operation.funct3;
    assign mdu_wait = core.ex_valid && core.operands.mdu_en && !core.stage_valid;
    assign mem_wait = core.mem_valid && !core.memory_valid;
    assign load_wait = core.slots.id_load_wait || core.slots.load_wait;
    assign redirect = core.redirect_valid;
`endif
`endif
endmodule
