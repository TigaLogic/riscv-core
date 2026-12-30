`timescale 1ns/1ps

// Shared datapath control encodings for the RV32IM single-cycle core.
package decode_ctrl_pkg;
    localparam logic [1:0] ALU_SRC_A_RS1  = 2'd0;
    localparam logic [1:0] ALU_SRC_A_PC   = 2'd1;
    localparam logic [1:0] ALU_SRC_A_ZERO = 2'd2;

    localparam logic ALU_SRC_B_RS2 = 1'b0;
    localparam logic ALU_SRC_B_IMM = 1'b1;

    localparam logic EXEC_ALU = 1'b0;
    localparam logic EXEC_MDU = 1'b1;

    localparam logic [1:0] WB_EXEC     = 2'd0;
    localparam logic [1:0] WB_LOAD     = 2'd1;
    localparam logic [1:0] WB_PC_PLUS4 = 2'd2;

    // Conditional branches are resolved by the external branch comparator.
    localparam logic [1:0] NEXT_PC_SEQ    = 2'd0;
    localparam logic [1:0] NEXT_PC_BRANCH = 2'd1;
    localparam logic [1:0] NEXT_PC_JAL    = 2'd2;
    localparam logic [1:0] NEXT_PC_JALR   = 2'd3;
endpackage
