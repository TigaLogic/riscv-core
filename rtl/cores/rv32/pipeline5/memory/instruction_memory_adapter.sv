`timescale 1ns/1ps

// Local synchronous ROM port. Every accepted request returns one response.
// Invalid addresses return an error without enabling the array.
module instruction_memory_adapter #(
    parameter logic [31:0] IMEM_BASE = 32'h0000_0000,
    parameter integer IMEM_ADDR_WIDTH = 13,
    parameter INIT_FILE = ""
) (
    input  logic clk, rst_n,
    input  logic req_valid,
    output logic req_ready,
    input  logic [31:0] req_pc,
    output logic rsp_valid,
    input  logic rsp_ready,
    output logic [31:0] rsp_instr,
    output logic rsp_error
);
    localparam logic [32:0] LIMIT = {1'b0,IMEM_BASE} + (33'd4 << IMEM_ADDR_WIDTH);
`ifndef SYNTHESIS
    initial begin
        if (IMEM_ADDR_WIDTH < 1 || IMEM_ADDR_WIDTH > 30 ||
            IMEM_BASE[1:0] != 0 || LIMIT > 33'h1_0000_0000)
            $fatal(1,"Invalid IMEM window");
    end
`endif

    logic occupied;
    wire [31:0] offset = req_pc - IMEM_BASE;
    wire valid_pc = req_pc[1:0] == 0 && req_pc >= IMEM_BASE && {1'b0,req_pc} < LIMIT;
    assign req_ready = rst_n && (!occupied || rsp_ready);
    assign rsp_valid = rst_n && occupied;
    wire accept = req_valid && req_ready;

    // A disabled ROM holds its registered output while the response waits.
    synchronous_instruction_memory #(.AW(IMEM_ADDR_WIDTH), .INIT_FILE(INIT_FILE)) rom (
        .clk(clk), .en(accept && valid_pc), .word_addr(offset[IMEM_ADDR_WIDTH+1:2]),
        .rdata(rsp_instr)
    );
    always_ff @(posedge clk) begin
        if (!rst_n)
            occupied <= 1'b0;
        else if (req_ready)
            occupied <= req_valid;

        // Meaningful only with rsp_valid.
        if (accept)
            rsp_error <= !valid_pc;
    end
endmodule
