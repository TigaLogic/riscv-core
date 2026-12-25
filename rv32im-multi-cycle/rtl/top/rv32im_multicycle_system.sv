`timescale 1ns/1ps

module rv32im_multicycle_system #(
    parameter logic [31:0] RESET_PC = control_pkg::RESET_PC,
    parameter logic [31:0] IMEM_BASE = control_pkg::IMEM_BASE,
    parameter logic [31:0] DMEM_BASE = control_pkg::DMEM_BASE,
    parameter integer IMEM_ADDR_WIDTH = control_pkg::IMEM_ADDR_WIDTH,
    parameter integer DMEM_ADDR_WIDTH = control_pkg::DMEM_ADDR_WIDTH,
    parameter bit ENABLE_M = control_pkg::ENABLE_M,
    parameter bit ENABLE_BENCH_MMIO = control_pkg::ENABLE_BENCH_MMIO,
    parameter IMEM_INIT_FILE = "",
    parameter DMEM_INIT_FILE = ""
) (
    input logic clk, rst_n,
    output control_pkg::fault_t fault_info,
    output control_pkg::debug_t debug_info,
    output control_pkg::retire_t retire
);
    logic imem_en, dmem_en;
    logic [31:0] imem_addr, dmem_addr, imem_rdata, dmem_rdata, dmem_wdata;
    logic [3:0] dmem_wstrb;
    logic [31:0] imem_offset, dmem_offset;

    rv32im_multicycle_core #(
        .RESET_PC(RESET_PC), .IMEM_BASE(IMEM_BASE), .DMEM_BASE(DMEM_BASE),
        .IMEM_ADDR_WIDTH(IMEM_ADDR_WIDTH), .DMEM_ADDR_WIDTH(DMEM_ADDR_WIDTH),
        .ENABLE_M(ENABLE_M), .ENABLE_BENCH_MMIO(ENABLE_BENCH_MMIO)
    ) core (
        .clk(clk), .rst_n(rst_n),
        .imem_en(imem_en), .imem_addr(imem_addr), .imem_rdata(imem_rdata),
        .dmem_en(dmem_en), .dmem_addr(dmem_addr), .dmem_rdata(dmem_rdata),
        .dmem_wdata(dmem_wdata), .dmem_wstrb(dmem_wstrb),
        .fault_info(fault_info), .debug_info(debug_info), .retire(retire)
    );

    // Only validated requests may reach the local word-indexed arrays.
    assign imem_offset = imem_addr - IMEM_BASE;
    assign dmem_offset = dmem_addr - DMEM_BASE;
    synchronous_instruction_memory #(
        .AW(IMEM_ADDR_WIDTH), .INIT_FILE(IMEM_INIT_FILE)
    ) imem (
        .clk(clk), .en(imem_en), .word_addr(imem_offset[IMEM_ADDR_WIDTH+1:2]),
        .rdata(imem_rdata)
    );
    synchronous_data_memory #(
        .AW(DMEM_ADDR_WIDTH), .INIT_FILE(DMEM_INIT_FILE)
    ) dmem (
        .clk(clk), .en(dmem_en), .word_addr(dmem_offset[DMEM_ADDR_WIDTH+1:2]),
        .wdata(dmem_wdata), .wstrb(dmem_wstrb), .rdata(dmem_rdata)
    );
endmodule
