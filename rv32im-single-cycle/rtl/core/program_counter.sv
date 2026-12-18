`timescale 1ns/1ps

// RV32IM single-cycle program counter with synchronous reset and enable.
module program_counter #(
    parameter logic [31:0] RESET_VECTOR = 32'h0000_0000
) (
    input  logic        clk,
    input  logic        rst,
    input  logic        pc_en,
    input  logic [31:0] next_pc,
    output logic [31:0] pc
);
    always_ff @(posedge clk) begin
        if (rst)
            pc <= RESET_VECTOR;
        else if (pc_en)
            pc <= next_pc;
    end
endmodule
