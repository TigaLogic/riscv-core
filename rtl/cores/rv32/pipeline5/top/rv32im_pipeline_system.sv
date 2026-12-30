`timescale 1ns/1ps

// Core with separate local instruction and data memories.
module rv32im_pipeline_system #(
    parameter logic [31:0] RESET_PC = 32'h0000_0000,
    parameter logic [31:0] IMEM_BASE = 32'h0000_0000,
    parameter logic [31:0] DMEM_BASE = 32'h0001_0000,
    parameter integer IMEM_ADDR_WIDTH = 13,
    parameter integer DMEM_ADDR_WIDTH = 13,
    parameter bit ENABLE_M = control_pkg::ENABLE_M,
    parameter integer DIV_STEPS = 2,
    parameter IMEM_INIT_FILE = "",
    parameter DMEM_INIT_FILE = ""
) (
    input  logic clk, rst_n,
    output control_pkg::fault_t fault_info,
    output control_pkg::retire_t retire
);
    logic i_req_valid, i_req_ready, i_rsp_valid, i_rsp_ready, i_rsp_error;
    logic [31:0] i_req_pc, i_rsp_instr;
    logic d_req_valid, d_req_ready, d_rsp_valid, d_rsp_ready;
    logic [31:0] d_req_addr, d_req_wdata, d_rsp_rdata;
    logic [3:0] d_req_wstrb;

    rv32im_pipeline_core #(
        .RESET_PC(RESET_PC), .DMEM_BASE(DMEM_BASE), .DMEM_ADDR_WIDTH(DMEM_ADDR_WIDTH),
        .ENABLE_M(ENABLE_M), .DIV_STEPS(DIV_STEPS)
    ) core (
        .clk(clk), .rst_n(rst_n),
        .imem_req_valid(i_req_valid), .imem_req_ready(i_req_ready), .imem_req_pc(i_req_pc),
        .imem_rsp_valid(i_rsp_valid), .imem_rsp_ready(i_rsp_ready),
        .imem_rsp_instr(i_rsp_instr), .imem_rsp_error(i_rsp_error),
        .dmem_req_valid(d_req_valid), .dmem_req_ready(d_req_ready),
        .dmem_req_addr(d_req_addr), .dmem_req_wdata(d_req_wdata), .dmem_req_wstrb(d_req_wstrb),
        .dmem_rsp_valid(d_rsp_valid), .dmem_rsp_ready(d_rsp_ready), .dmem_rsp_rdata(d_rsp_rdata),
        .commit_ready(1'b1), .fault_info(fault_info), .retire(retire)
    );
    instruction_memory_adapter #(
        .IMEM_BASE(IMEM_BASE), .IMEM_ADDR_WIDTH(IMEM_ADDR_WIDTH), .INIT_FILE(IMEM_INIT_FILE)
    ) imem (
        .clk(clk), .rst_n(rst_n),
        .req_valid(i_req_valid), .req_ready(i_req_ready), .req_pc(i_req_pc),
        .rsp_valid(i_rsp_valid), .rsp_ready(i_rsp_ready),
        .rsp_instr(i_rsp_instr), .rsp_error(i_rsp_error)
    );
    data_memory_adapter #(
        .DMEM_BASE(DMEM_BASE), .DMEM_ADDR_WIDTH(DMEM_ADDR_WIDTH), .INIT_FILE(DMEM_INIT_FILE)
    ) dmem (
        .clk(clk), .rst_n(rst_n),
        .req_valid(d_req_valid), .req_ready(d_req_ready),
        .req_addr(d_req_addr), .req_wdata(d_req_wdata), .req_wstrb(d_req_wstrb),
        .rsp_valid(d_rsp_valid), .rsp_ready(d_rsp_ready), .rsp_rdata(d_rsp_rdata)
    );
endmodule
