`timescale 1ns/1ps

// Five-stage in-order core. With ENABLE_M clear, RV32M encodings are
// illegal and stop the core, and no MDU is built.
module rv32im_pipeline_core #(
    parameter logic [31:0] RESET_PC = 32'h0000_0000,
    parameter logic [31:0] DMEM_BASE = 32'h0001_0000,
    parameter integer DMEM_ADDR_WIDTH = 13,
    parameter bit ENABLE_M = control_pkg::ENABLE_M,
    parameter integer DIV_STEPS = 2
) (
    input  logic clk, rst_n,

    output logic imem_req_valid,
    input  logic imem_req_ready,
    output logic [31:0] imem_req_pc,
    input  logic imem_rsp_valid,
    output logic imem_rsp_ready,
    input  logic [31:0] imem_rsp_instr,
    input  logic imem_rsp_error,

    output logic dmem_req_valid,
    input  logic dmem_req_ready,
    output logic [31:0] dmem_req_addr, dmem_req_wdata,
    output logic [3:0] dmem_req_wstrb,
    input  logic dmem_rsp_valid,
    output logic dmem_rsp_ready,
    input  logic [31:0] dmem_rsp_rdata,

    // Tie high when the retirement sink is always available.
    input  logic commit_ready,
    output control_pkg::fault_t fault_info,
    output control_pkg::retire_t retire
);
    // Icarus 11 cannot elaborate package-qualified declarations here.
    import decode_pkg::id_ex_t;
    import execute_pkg::ex_mem_t;
    import memory_pkg::mem_wb_t;

    logic stop, redirect_valid, cancel_ex;
    logic [31:0] redirect_pc;

    logic fetch_valid, fetch_ready, fetch_error;
    logic [31:0] fetch_pc, fetch_instr;
    logic id_valid, id_ready, id_error;
    logic [31:0] id_pc, id_instr;
    logic decode_valid, decode_ready, ex_valid, ex_ready;
    logic execute_valid, execute_ready, mem_valid, mem_ready;
    logic memory_valid, memory_ready, wb_valid, wb_ready;
    logic slot_fetch_valid, slot_id_hold, slot_id_ready, slot_decode_valid;
    id_ex_t decoded, operands;
    ex_mem_t computed, executed, operation;
    logic stage_valid, stage_ready;
    logic mdu_req_valid, mdu_req_ready, mdu_rsp_valid, mdu_rsp_ready;
    logic [31:0] mdu_result;
    mem_wb_t completed, commit;
    logic wb_fire, wb_reg_write;
    logic [4:0] wb_rd;
    logic [31:0] wb_data;

    fetch_stage #(.RESET_PC(RESET_PC)) fetch (
        .clk(clk), .rst_n(rst_n),
        .redirect_valid(redirect_valid), .redirect_pc(redirect_pc),
        .req_valid(imem_req_valid), .req_ready(imem_req_ready), .req_pc(imem_req_pc),
        .rsp_valid(imem_rsp_valid), .rsp_ready(imem_rsp_ready),
        .rsp_instr(imem_rsp_instr), .rsp_error(imem_rsp_error),
        .out_valid(fetch_valid), .out_ready(fetch_ready),
        .out_pc(fetch_pc), .out_instr(fetch_instr), .out_error(fetch_error)
    );

    branch_flush flush_control (
        .redirect_valid(redirect_valid), .stop(stop),
        .memory_valid(memory_valid), .memory_fault(memory_pkg::has_fault(completed)),
        .cancel_ex(cancel_ex),
        .fetch_valid(fetch_valid), .id_hold(1'b0),
        .id_ready(id_ready), .decode_valid(decode_valid),
        .slot_fetch_valid(slot_fetch_valid), .slot_id_hold(slot_id_hold),
        .slot_id_ready(slot_id_ready), .slot_decode_valid(slot_decode_valid)
    );

    pipeline_control slots (
        .clk(clk), .rst_n(rst_n), .stop(stop),
        .id_hold(slot_id_hold), .ex_hold(1'b0),
        .fetch_valid(slot_fetch_valid), .fetch_ready(fetch_ready),
        .fetch_pc(fetch_pc), .fetch_instr(fetch_instr), .fetch_error(fetch_error),
        .id_valid(id_valid), .id_ready(slot_id_ready),
        .id_pc(id_pc), .id_instr(id_instr), .id_error(id_error),
        .decode_valid(slot_decode_valid), .decode_ready(decode_ready), .decoded(decoded),
        .ex_valid(ex_valid), .ex_ready(ex_ready), .operands(operands),
        .execute_valid(execute_valid), .execute_ready(execute_ready), .executed(executed),
        .mem_valid(mem_valid), .mem_ready(mem_ready), .operation(operation),
        .memory_valid(memory_valid), .memory_ready(memory_ready), .completed(completed),
        .wb_valid(wb_valid), .wb_ready(wb_ready), .commit(commit)
    );

    decode_stage #(.ENABLE_M(ENABLE_M)) decode (
        .clk(clk), .rst_n(rst_n), .flush(1'b0),
        .in_valid(id_valid), .in_ready(id_ready),
        .in_pc(id_pc), .in_instr(id_instr), .in_error(id_error),
        .out_valid(decode_valid), .out_ready(decode_ready), .decoded(decoded),
        .wb_fire(wb_fire), .wb_reg_write(wb_reg_write), .wb_rd(wb_rd), .wb_data(wb_data)
    );

    execute_stage execute (
        .rst_n(rst_n), .flush(cancel_ex),
        .in_valid(stage_valid), .in_ready(stage_ready), .decoded(operands),
        .out_valid(execute_valid), .out_ready(execute_ready), .executed(computed),
        .redirect_valid(redirect_valid), .redirect_pc(redirect_pc)
    );

    execution_control ex_control (
        .clk(clk), .rst_n(rst_n), .cancel(cancel_ex),
        .slot_valid(ex_valid), .slot_ready(ex_ready), .mdu_en(operands.mdu_en),
        .stage_valid(stage_valid), .stage_ready(stage_ready),
        .computed(computed), .executed(executed),
        .mdu_req_valid(mdu_req_valid), .mdu_req_ready(mdu_req_ready),
        .mdu_rsp_valid(mdu_rsp_valid), .mdu_rsp_ready(mdu_rsp_ready),
        .mdu_result(mdu_result)
    );
    if (ENABLE_M) begin : gen_m
        pipeline_mdu #(.DIV_STEPS(DIV_STEPS)) mdu (
            .clk(clk), .rst_n(rst_n), .flush(cancel_ex),
            .in_valid(mdu_req_valid), .in_ready(mdu_req_ready),
            .op(operands.funct3), .a(operands.rs1_data), .b(operands.rs2_data),
            .out_valid(mdu_rsp_valid), .out_ready(mdu_rsp_ready), .result(mdu_result)
        );
    end else begin : gen_no_m
        assign {mdu_req_ready,mdu_rsp_valid,mdu_result} = '0;
    end

    memory_stage #(.DMEM_BASE(DMEM_BASE), .DMEM_ADDR_WIDTH(DMEM_ADDR_WIDTH)) memory (
        .clk(clk), .rst_n(rst_n),
        .in_valid(mem_valid), .in_ready(mem_ready), .executed(operation),
        .out_valid(memory_valid), .out_ready(memory_ready), .completed(completed),
        .req_valid(dmem_req_valid), .req_ready(dmem_req_ready),
        .req_addr(dmem_req_addr), .req_wdata(dmem_req_wdata), .req_wstrb(dmem_req_wstrb),
        .rsp_valid(dmem_rsp_valid), .rsp_ready(dmem_rsp_ready), .rsp_rdata(dmem_rsp_rdata)
    );

    writeback_stage writeback (
        .clk(clk), .rst_n(rst_n),
        .in_valid(wb_valid), .in_ready(wb_ready), .completed(commit),
        .commit_ready(commit_ready),
        .wb_fire(wb_fire), .wb_reg_write(wb_reg_write), .wb_rd(wb_rd), .wb_data(wb_data),
        .stop(stop), .retire(retire), .fault_info(fault_info)
    );
endmodule
