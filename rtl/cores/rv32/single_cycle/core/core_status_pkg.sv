`timescale 1ns/1ps

// v0.1 halt-on-fault and system-stop reason encodings.
package core_status_pkg;
    localparam logic [3:0] STOP_NONE            = 4'd0;
    localparam logic [3:0] STOP_PC_MISALIGN     = 4'd1;
    localparam logic [3:0] STOP_IMEM_ACCESS     = 4'd2;
    localparam logic [3:0] STOP_ILLEGAL         = 4'd3;
    localparam logic [3:0] STOP_TARGET_MISALIGN = 4'd4;
    localparam logic [3:0] STOP_LOAD_MISALIGN   = 4'd5;
    localparam logic [3:0] STOP_STORE_MISALIGN  = 4'd6;
    localparam logic [3:0] STOP_LOAD_ACCESS     = 4'd7;
    localparam logic [3:0] STOP_STORE_ACCESS    = 4'd8;
    localparam logic [3:0] STOP_ECALL           = 4'd9;
    localparam logic [3:0] STOP_EBREAK          = 4'd10;
endpackage
