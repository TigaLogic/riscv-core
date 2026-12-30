`timescale 1ns/1ps

// Single-cycle RV32IM system with independent Core, IMEM and DMEM instances.
module rv32im_system_top #(
    parameter logic [31:0] RESET_VECTOR     = 32'h0000_0000,
    parameter integer      IMEM_DEPTH_WORDS = 256,
    parameter logic [31:0] IMEM_BASE_ADDR   = 32'h0000_0000,
    parameter              IMEM_INIT_FILE   = "",
    parameter integer      DMEM_DEPTH_WORDS = 256,
    parameter logic [31:0] DMEM_BASE_ADDR   = 32'h0000_0000
) (
    input  logic        clk,
    input  logic        rst,
    output logic        halted,
    output logic        fault,
    output logic [3:0]  stop_reason,
    output logic [31:0] debug_pc,
    output logic        commit_valid,
    output logic [31:0] commit_pc,
    output logic [31:0] commit_instr,
    output logic [31:0] commit_next_pc,
    output logic        commit_reg_write,
    output logic [4:0]  commit_rd,
    output logic [31:0] commit_wdata
);
    logic [31:0] imem_addr, imem_rdata, dmem_addr, dmem_wdata, dmem_rdata;
    logic imem_access_fault, dmem_access_fault, dmem_ren, dmem_wen;
    logic [3:0] dmem_wstrb;

    rv32im_core #(.RESET_VECTOR(RESET_VECTOR)) core (
        .clk(clk), .rst(rst), .imem_addr(imem_addr), .imem_rdata(imem_rdata),
        .imem_access_fault(imem_access_fault), .dmem_addr(dmem_addr),
        .dmem_ren(dmem_ren), .dmem_wen(dmem_wen), .dmem_wdata(dmem_wdata),
        .dmem_wstrb(dmem_wstrb), .dmem_rdata(dmem_rdata), .dmem_access_fault(dmem_access_fault),
        .halted(halted), .fault(fault), .stop_reason(stop_reason), .debug_pc(debug_pc),
        .commit_valid(commit_valid), .commit_pc(commit_pc), .commit_instr(commit_instr),
        .commit_next_pc(commit_next_pc), .commit_reg_write(commit_reg_write),
        .commit_rd(commit_rd), .commit_wdata(commit_wdata)
    );

    instruction_memory #(
        .DEPTH_WORDS(IMEM_DEPTH_WORDS), .BASE_ADDR(IMEM_BASE_ADDR), .INIT_FILE(IMEM_INIT_FILE)
    ) imem (
        .imem_addr(imem_addr), .imem_rdata(imem_rdata), .imem_access_fault(imem_access_fault)
    );

    data_memory #(.DEPTH_WORDS(DMEM_DEPTH_WORDS), .BASE_ADDR(DMEM_BASE_ADDR)) dmem (
        .clk(clk), .dmem_addr(dmem_addr), .dmem_ren(dmem_ren), .dmem_wen(dmem_wen),
        .dmem_wdata(dmem_wdata), .dmem_wstrb(dmem_wstrb),
        .dmem_rdata(dmem_rdata), .dmem_access_fault(dmem_access_fault)
    );
endmodule
