`timescale 1ns/1ps

// Shared RV32I ALU controls. The low three bits follow funct3; bit 3
// selects SUB or SRA after the decoder has validated the instruction.
package alu_op_pkg;
    localparam logic [3:0] ALU_ADD  = 4'h0;
    localparam logic [3:0] ALU_SUB  = 4'h8;
    localparam logic [3:0] ALU_AND  = 4'h7;
    localparam logic [3:0] ALU_OR   = 4'h6;
    localparam logic [3:0] ALU_XOR  = 4'h4;
    localparam logic [3:0] ALU_SLL  = 4'h1;
    localparam logic [3:0] ALU_SRL  = 4'h5;
    localparam logic [3:0] ALU_SRA  = 4'hD;
    localparam logic [3:0] ALU_SLT  = 4'h2;
    localparam logic [3:0] ALU_SLTU = 4'h3;
endpackage
