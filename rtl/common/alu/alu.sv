`timescale 1ns/1ps

// Combinational integer ALU. ADD and SUB return the low XLEN result bits.
module alu #(
    parameter integer XLEN = 32
) (
    input  logic [XLEN-1:0] a,
    input  logic [XLEN-1:0] b,
    input  logic [3:0]      alu_op,
    output logic [XLEN-1:0] alu_result
);
    import alu_op_pkg::*;

    localparam integer SHAMT_WIDTH = (XLEN > 1) ? $clog2(XLEN) : 1;
    logic [SHAMT_WIDTH-1:0] shamt;

    // RV32 uses b[4:0]. A single-bit datapath has an effective shift of zero.
    assign shamt = (XLEN > 1) ? b[SHAMT_WIDTH-1:0] : '0;

`ifndef SYNTHESIS
    initial begin
        if (XLEN < 1)
            $fatal(1, "ALU XLEN must be positive");
    end
`endif

    always_comb begin
        case (alu_op)
            ALU_ADD:  alu_result = a + b;
            ALU_SUB:  alu_result = a - b;
            ALU_AND:  alu_result = a & b;
            ALU_OR:   alu_result = a | b;
            ALU_XOR:  alu_result = a ^ b;
            ALU_SLL:  alu_result = a << shamt;
            ALU_SRL:  alu_result = a >> shamt;
            ALU_SRA:  alu_result = $signed(a) >>> shamt;
            ALU_SLT:  alu_result = {{(XLEN-1){1'b0}}, ($signed(a) < $signed(b))};
            ALU_SLTU: alu_result = {{(XLEN-1){1'b0}}, (a < b)};
            default:  alu_result = '0;
        endcase
    end
endmodule
