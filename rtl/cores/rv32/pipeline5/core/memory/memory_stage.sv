`timescale 1ns/1ps

// EX/MEM owns the instruction until its transfer to MEM/WB, including
// the interval between request acceptance and response consumption.
module memory_stage #(
    parameter logic [31:0] DMEM_BASE = 32'h0001_0000,
    parameter integer DMEM_ADDR_WIDTH = 13
) (
    input  logic clk, rst_n,
    input  logic in_valid,
    output logic in_ready,
    input  execute_pkg::ex_mem_t executed,
    output logic out_valid,
    input  logic out_ready,
    output memory_pkg::mem_wb_t completed,
    output logic req_valid,
    input  logic req_ready,
    output logic [31:0] req_addr, req_wdata,
    output logic [3:0] req_wstrb,
    input  logic rsp_valid,
    output logic rsp_ready,
    input  logic [31:0] rsp_rdata
);
    localparam logic [32:0] LIMIT = {1'b0,DMEM_BASE} + (33'd4 << DMEM_ADDR_WIDTH);
`ifndef SYNTHESIS
    initial begin
        if (DMEM_ADDR_WIDTH < 1 || DMEM_ADDR_WIDTH > 30 ||
            DMEM_BASE[1:0] != 0 || LIMIT > 33'h1_0000_0000)
            $fatal(1,"Invalid DMEM window");
    end
`endif

    logic pending;
    logic [31:0] load_result;
    logic misalign;
    logic [3:0] read_mask;
    wire active = rst_n && in_valid;
    wire prior_fault = executed.fetch_error || executed.illegal_instr ||
                       executed.ecall_req || executed.ebreak_req || executed.target_misaligned ||
                       executed.load_misaligned || executed.store_misaligned;
    wire access = active && !prior_fault && (executed.mem_read || executed.mem_write);
    wire in_range = executed.mem_addr >= DMEM_BASE && {1'b0,executed.mem_addr} < LIMIT;
    wire transaction = access && !misalign && in_range;
    wire normal = active && !prior_fault && (!access || transaction);

    load_store_unit lsu (
        .alu_result(executed.mem_addr), .rs2_data(executed.store_data),
        .funct3(executed.funct3), .mem_read(executed.mem_read), .mem_write(executed.mem_write),
        .dmem_rdata(rsp_rdata), .dmem_addr(req_addr), .dmem_wdata(req_wdata),
        .dmem_wstrb(req_wstrb), .load_result(load_result), .misalign(misalign)
    );

    assign req_valid = transaction && !pending;
    assign rsp_ready = rst_n && pending && out_ready;
    assign out_valid = active && (!transaction || (pending && rsp_valid));
    assign in_ready = rst_n && out_ready && (!transaction || (pending && rsp_valid));
    always_ff @(posedge clk) begin
        if (!rst_n || (rsp_valid && rsp_ready))
            pending <= 1'b0;
        else if (req_valid && req_ready)
            pending <= 1'b1;
    end

    // Trace masks refer to lanes of the aligned little-endian word.
    always @* begin
        case (executed.funct3)
            3'b000, 3'b100: read_mask = 4'b0001 << executed.mem_addr[1:0];
            3'b001, 3'b101: read_mask = executed.mem_addr[1] ? 4'b1100 : 4'b0011;
            3'b010: read_mask = 4'b1111;
            default: read_mask = 4'b0;
        endcase
    end
    assign completed.pc = executed.pc;
    assign completed.instr = executed.instr;
    assign completed.next_pc = executed.next_pc;
    assign completed.rd = executed.rd;
    assign completed.reg_write = normal && executed.reg_write && executed.rd != 0;
    assign completed.result = executed.mem_read ? load_result : executed.result;
    assign completed.mem_addr = executed.mem_addr;
    assign completed.mem_rmask = transaction && executed.mem_read ? read_mask : 4'b0;
    assign completed.mem_wstrb = transaction ? req_wstrb : 4'b0;
    assign completed.mem_rdata = transaction && executed.mem_read ? rsp_rdata : 32'b0;
    assign completed.mem_wdata = transaction && executed.mem_write ? req_wdata : 32'b0;
    assign completed.fetch_error = active && executed.fetch_error;
    assign completed.illegal_instr = active && executed.illegal_instr;
    assign completed.ecall_req = active && executed.ecall_req;
    assign completed.ebreak_req = active && executed.ebreak_req;
    assign completed.target_misaligned = active && executed.target_misaligned;
    assign completed.load_misaligned = active && (executed.load_misaligned ||
                                                  (access && executed.mem_read && misalign));
    assign completed.store_misaligned = active && (executed.store_misaligned ||
                                                   (access && executed.mem_write && misalign));
    assign completed.load_access = access && executed.mem_read && !misalign && !in_range;
    assign completed.store_access = access && executed.mem_write && !misalign && !in_range;
endmodule
