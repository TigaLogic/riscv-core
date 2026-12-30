`timescale 1ns/1ps

module rv32im_multicycle_core #(
    parameter logic [31:0] RESET_PC = control_pkg::RESET_PC,
    parameter logic [31:0] IMEM_BASE = control_pkg::IMEM_BASE,
    parameter logic [31:0] DMEM_BASE = control_pkg::DMEM_BASE,
    parameter integer IMEM_ADDR_WIDTH = control_pkg::IMEM_ADDR_WIDTH,
    parameter integer DMEM_ADDR_WIDTH = control_pkg::DMEM_ADDR_WIDTH,
    parameter bit ENABLE_M = control_pkg::ENABLE_M,
    parameter bit ENABLE_BENCH_MMIO = control_pkg::ENABLE_BENCH_MMIO
) (
    input logic clk, rst_n,
    output logic imem_en,
    output logic [31:0] imem_addr,
    input logic [31:0] imem_rdata,
    output logic dmem_en,
    output logic [31:0] dmem_addr, dmem_wdata,
    output logic [3:0] dmem_wstrb,
    input logic [31:0] dmem_rdata,
    output control_pkg::fault_t fault_info,
    output control_pkg::debug_t debug_info,
    output control_pkg::retire_t retire
);
    import control_pkg::*;

    localparam logic [32:0] IMEM_BYTES = 33'd4 << IMEM_ADDR_WIDTH;
    localparam logic [32:0] DMEM_BYTES = 33'd4 << DMEM_ADDR_WIDTH;
    localparam logic [32:0] IMEM_END = {1'b0, IMEM_BASE} + IMEM_BYTES;
    localparam logic [32:0] DMEM_END = {1'b0, DMEM_BASE} + DMEM_BYTES;

    logic mdu_busy, mdu_done;
    logic [31:0] mdu_result, a, b;
    decoded_t decoded;
    ctrl_t ctrl;
    state_t state, next_state;
    fault_cause_t fault_event;
    fault_t first_fault;
    retire_t payload;
    logic [31:0] pc, instr_pc, instr, alu_result, aluout;
    logic [31:0] candidate_addr;
    logic [63:0] order_q;
    logic fetch_valid, data_valid, data_misalign, target_misalign, branch_taken;
    logic retire_valid;

    // data_valid relies on this alignment, so reject it in synthesis as well.
    // Icarus 11 cannot parse elaboration tasks and uses the $fatal checks below.
`ifndef __ICARUS__
    if (DMEM_ADDR_WIDTH < 1 || DMEM_ADDR_WIDTH > 30 ||
        ({1'b0,DMEM_BASE} & (DMEM_BYTES-1)) != 0) begin : gen_bad_dmem_window
        $error("DMEM_BASE must be aligned to a window of 2^3 to 2^32 bytes");
    end
`endif

`ifndef SYNTHESIS
    initial begin
        if (IMEM_ADDR_WIDTH < 1 || IMEM_ADDR_WIDTH > 30 ||
            DMEM_ADDR_WIDTH < 1 || DMEM_ADDR_WIDTH > 30)
            $fatal(1, "Word index widths must be in [1,30]");
        if (({1'b0,IMEM_BASE} & (IMEM_BYTES-1)) != 0 ||
            ({1'b0,DMEM_BASE} & (DMEM_BYTES-1)) != 0)
            $fatal(1, "Memory bases must be aligned to their window sizes");
        if (IMEM_END > 33'h1_0000_0000 || DMEM_END > 33'h1_0000_0000 ||
            (IMEM_BASE < DMEM_END && DMEM_BASE < IMEM_END))
            $fatal(1, "Overlapping or wrapping memory windows");
    end
`endif

    // Compare the exclusive end in 33 bits, including a final byte at FFFFFFFF.
    assign fetch_valid = pc >= IMEM_BASE && {1'b0,pc} + 33'd4 <= IMEM_END;
    assign candidate_addr = (state == S_EX_MEM) ? alu_result : aluout;
    // An aligned power-of-two window needs only its upper address bits checked.
    // An access can cross its end only if misaligned; that fault has priority.
    assign data_valid = (candidate_addr >> (DMEM_ADDR_WIDTH + 2)) ==
                        (DMEM_BASE >> (DMEM_ADDR_WIDTH + 2));

    multicycle_decoder #(.ENABLE_M(ENABLE_M)) decoder (
        .instr(instr), .decoded(decoded)
    );
    if (ENABLE_M) begin : gen_m
        multicycle_mdu mdu (
            .clk(clk), .rst_n(rst_n), .start(ctrl.mdu_start), .op(ctrl.mdu_op),
            .a(a), .b(b), .busy(mdu_busy), .done(mdu_done), .result(mdu_result)
        );
    end else begin : gen_rv32i
        assign mdu_busy = 1'b0;
        assign mdu_done = 1'b0;
        assign mdu_result = 32'b0;
    end

    control_unit controller (
        .clk(clk), .rst_n(rst_n), .decoded(decoded),
        .fetch_valid(fetch_valid), .data_valid(data_valid),
        .data_misalign(data_misalign), .target_misalign(target_misalign),
        .branch_taken(branch_taken), .mdu_busy(mdu_busy), .mdu_done(mdu_done),
        .state(state), .next_state(next_state), .ctrl(ctrl),
        .retire_valid(retire_valid), .fault_event(fault_event)
    );
    datapath #(.RESET_PC(RESET_PC)) dp (
        .clk(clk), .rst_n(rst_n), .ctrl(ctrl), .decoded(decoded),
        .imem_rdata(imem_rdata), .dmem_rdata(dmem_rdata), .mdu_result(mdu_result),
        .pc(pc), .instr_pc(instr_pc), .instr(instr), .alu_result(alu_result),
        .aluout(aluout), .a(a), .b(b), .dmem_wdata(dmem_wdata), .dmem_wstrb(dmem_wstrb),
        .data_misalign(data_misalign), .target_misalign(target_misalign),
        .branch_taken(branch_taken), .retire_data(payload)
    );

    // The controller suppresses every grant in reset, on a fault and in FAULT.
    assign imem_en = ctrl.imem_en;
    assign imem_addr = pc;
    assign dmem_en = ctrl.dmem_en;
    assign dmem_addr = aluout;

    assign debug_info.debug_pc = pc;
    assign debug_info.debug_instr_pc = instr_pc;
    assign debug_info.debug_instr = instr;
    assign debug_info.debug_state = state;

    // The edge that retires instruction N increments the order for N+1.
    always_ff @(posedge clk) begin
        if (!rst_n) order_q <= 0;
        else if (retire_valid) order_q <= order_q + 64'd1;
    end
    always @* begin
        retire = payload;
        retire.retire_valid = retire_valid;
        retire.retire_order = order_q;
    end

    // Track the candidate metadata until the first fault stops the capture.
    // Its enable is registered, so the late fault decision drives only the
    // sticky bit and cause. Hide the candidate until a fault is recorded.
    // The physical PC has already advanced on all non-fetch faults.
    always_ff @(posedge clk) begin
        if (!rst_n)
            first_fault.fault <= 1'b0;
        else if (!first_fault.fault) begin
            first_fault.fault <= (fault_event != NONE);
            first_fault.fault_cause <= fault_event;
            first_fault.fault_pc <= (state == S_IF_REQ) ? pc : instr_pc;
            first_fault.fault_instr_valid <= (state != S_IF_REQ);
            first_fault.fault_instr <= (state == S_IF_REQ) ? 32'b0 : instr;
            case (state)
                S_IF_REQ: first_fault.fault_addr <= pc;
                S_EX_MEM: first_fault.fault_addr <= alu_result;
                S_MEM_RD_REQ, S_MEM_WR, S_EX_BRANCH: first_fault.fault_addr <= aluout;
                S_EX_JAL: first_fault.fault_addr <= alu_result;
                S_EX_JALR: first_fault.fault_addr <= {alu_result[31:1],1'b0};
                default: first_fault.fault_addr <= 0;
            endcase
        end
    end
    assign fault_info = first_fault.fault ? first_fault : '0;
endmodule
