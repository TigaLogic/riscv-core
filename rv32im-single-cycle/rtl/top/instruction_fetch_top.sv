`timescale 1ns/1ps

// Fetch integration top: the core-side fetch unit and IMEM are separate
// instances connected through the v0.1 Harvard instruction-memory interface.
module instruction_fetch_top #(
    parameter logic [31:0] RESET_VECTOR = 32'h0000_0000,
    parameter integer      DEPTH_WORDS  = 256,
    parameter logic [31:0] BASE_ADDR    = 32'h0000_0000,
    parameter              INIT_FILE    = ""
) (
    input  logic        clk,
    input  logic        rst,
    input  logic        fetch_en,
    output logic [31:0] pc,
    output logic [31:0] instr,
    output logic        fetch_valid,
    output logic        imem_access_fault,
    output logic        halted
);
    logic [31:0] imem_rdata;

    instruction_fetch #(
        .RESET_VECTOR(RESET_VECTOR)
    ) fetch_unit (
        .clk(clk),
        .rst(rst),
        .fetch_en(fetch_en),
        .imem_addr(pc),
        .imem_rdata(imem_rdata),
        .imem_access_fault(imem_access_fault),
        .instr(instr),
        .fetch_valid(fetch_valid),
        .halted(halted)
    );

    instruction_memory #(
        .DEPTH_WORDS(DEPTH_WORDS),
        .BASE_ADDR(BASE_ADDR),
        .INIT_FILE(INIT_FILE)
    ) imem (
        .imem_addr(pc),
        .imem_rdata(imem_rdata),
        .imem_access_fault(imem_access_fault)
    );
endmodule
