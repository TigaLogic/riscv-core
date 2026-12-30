`timescale 1ns/1ps
`ifndef VIEW_DATA_IMAGE
`define VIEW_DATA_IMAGE 1
`endif

// Waveform top: the regression testbench plus flat, named copies of the
// signals that explain one instruction's path. Used for replays only.
module pipeline_view;
    rv32i_pipeline_regression_tb #(.ENABLE_M(1'b1), .DATA_IMAGE(`VIEW_DATA_IMAGE)) tb ();

    wire clk = tb.clk;
    wire rst_n = tb.rst_n;

    // Fetch
    wire if_req_valid = tb.i_req_valid;
    wire if_req_ready = tb.i_req_ready;
    wire [31:0] if_req_pc = tb.i_pc;
    wire redirect_valid = tb.dut.redirect_valid;
    wire [31:0] redirect_pc = tb.dut.redirect_pc;

    // Slot occupancy and PC. A slot is named by the stage that reads it.
    wire id_full = tb.dut.slots.if_id.occupied;
    wire ex_full = tb.dut.slots.id_ex.occupied;
    wire mem_full = tb.dut.slots.ex_mem.occupied;
    wire wb_full = tb.dut.slots.mem_wb.occupied;
    wire [31:0] id_pc = tb.dut.id_pc;
    wire [31:0] ex_pc = tb.dut.operands.pc;
    wire [31:0] mem_pc = tb.dut.operation.pc;
    wire [31:0] wb_pc = tb.dut.commit.pc;
    wire id_load_wait = tb.dut.slots.id_load_wait;

    // Execute: operands after forwarding. The hits are {rs2,rs1} register number
    // matches. If both stages hit, EX/MEM is newer and supplies the value.
    wire ex_fire = tb.dut.execute_valid && tb.dut.execute_ready;
    wire [31:0] ex_a = tb.dut.operands.rs1_data;
    wire [31:0] ex_b = tb.dut.operands.rs2_data;
    wire [1:0] ex_hit_mem = tb.dut.slots.forwarding.mem_hit;
    wire [1:0] ex_hit_wb = tb.dut.slots.forwarding.wb_hit;
    wire [1:0] ex_saved = tb.dut.slots.forwarding.saved;
    wire [31:0] ex_result = tb.dut.executed.result;

    // MDU
    wire mdu_req_valid = tb.dut.mdu_req_valid;
    wire mdu_req_ready = tb.dut.mdu_req_ready;
    wire mdu_issued = tb.dut.ex_control.issued;
    wire mdu_rsp_valid = tb.dut.mdu_rsp_valid;
    wire mdu_rsp_ready = tb.dut.mdu_rsp_ready;
    wire [31:0] mdu_result = tb.dut.mdu_result;

    // Data memory port
    wire d_req_valid = tb.d_req_valid;
    wire d_req_ready = tb.d_req_ready;
    wire [31:0] d_addr = tb.d_addr;
    wire [3:0] d_wstrb = tb.d_wstrb;
    wire [31:0] d_wdata = tb.d_wdata;
    wire d_rsp_valid = tb.d_ram_valid && tb.allow_drsp;
    wire d_rsp_ready = tb.d_rsp_ready;
    wire [31:0] d_rdata = tb.d_rdata;
    wire ram_en = tb.dmem.ram.en;

    // Retirement and stop
    wire commit_ready = tb.commit_ready;
    wire retire_valid = tb.retire.retire_valid;
    wire [31:0] retire_order = tb.retire.retire_order[31:0];
    wire rd_we = tb.retire.retire_rd_we;
    wire [4:0] rd = tb.retire.retire_rd_addr;
    wire [31:0] rd_data = tb.retire.retire_rd_data;
    wire cancel_ex = tb.dut.cancel_ex;
    wire stop = tb.dut.stop;
    wire fault = tb.fault_info.fault;
    wire [3:0] fault_cause = tb.fault_info.fault_cause;
endmodule
