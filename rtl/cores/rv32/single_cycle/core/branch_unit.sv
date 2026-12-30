`timescale 1ns/1ps

// RV32I conditional branch comparison, qualified by the decoded enable.
module branch_unit (
    input  logic [31:0] rs1_data,
    input  logic [31:0] rs2_data,
    input  logic [2:0]  funct3,
    input  logic        branch_en,
    output logic        branch_taken
);
    logic cmp_true;

    always_comb begin
        case (funct3)
            3'b000: cmp_true = (rs1_data == rs2_data);                   // BEQ
            3'b001: cmp_true = (rs1_data != rs2_data);                   // BNE
            3'b100: cmp_true = ($signed(rs1_data) <  $signed(rs2_data)); // BLT
            3'b101: cmp_true = ($signed(rs1_data) >= $signed(rs2_data)); // BGE
            3'b110: cmp_true = (rs1_data <  rs2_data);                   // BLTU
            3'b111: cmp_true = (rs1_data >= rs2_data);                   // BGEU
            default: cmp_true = 1'b0;
        endcase
    end

    assign branch_taken = branch_en && cmp_true;
endmodule
