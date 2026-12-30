`timescale 1ns/1ps

// In-order retirement sink. WB consumes the oldest token, including faults.
module writeback_stage (
    input  logic clk, rst_n,
    input  logic in_valid,
    output logic in_ready,
    input  memory_pkg::mem_wb_t completed,
    input  logic commit_ready,
    output logic wb_fire, wb_reg_write,
    output logic [4:0] wb_rd,
    output logic [31:0] wb_data,
    output logic stop,
    output control_pkg::retire_t retire,
    output control_pkg::fault_t fault_info
);
    import control_pkg::*;

    logic [63:0] order_q;
    fault_cause_t cause;
    logic [31:0] fault_addr;

    // Preserve the first failing stage and the original byte address.
    always @* begin
        cause = NONE;
        fault_addr = 32'b0;
        if (completed.fetch_error) begin
            if (|completed.pc[1:0]) cause = INSTR_MISALIGNED;
            else cause = INSTR_ACCESS;
            fault_addr = completed.pc;
        end else if (completed.illegal_instr)
            cause = ILLEGAL_INSTR;
        else if (completed.ecall_req)
            cause = ECALL;
        else if (completed.ebreak_req)
            cause = EBREAK;
        else if (completed.target_misaligned) begin
            cause = INSTR_MISALIGNED;
            fault_addr = completed.next_pc;
        end else if (completed.load_misaligned) begin
            cause = LOAD_MISALIGNED;
            fault_addr = completed.mem_addr;
        end else if (completed.store_misaligned) begin
            cause = STORE_MISALIGNED;
            fault_addr = completed.mem_addr;
        end else if (completed.load_access) begin
            cause = LOAD_ACCESS;
            fault_addr = completed.mem_addr;
        end else if (completed.store_access) begin
            cause = STORE_ACCESS;
            fault_addr = completed.mem_addr;
        end
    end

    // Stop younger requests even when the fault is waiting for acceptance.
    wire fault_pending = in_valid && cause != NONE;
    assign stop = rst_n && (fault_info.fault || fault_pending);
    assign in_ready = rst_n && !fault_info.fault && commit_ready;
    assign wb_fire = in_valid && in_ready && !fault_pending;
    assign wb_reg_write = wb_fire && completed.reg_write && completed.rd != 0;
    assign wb_rd = wb_reg_write ? completed.rd : 5'b0;
    assign wb_data = wb_reg_write ? completed.result : 32'b0;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            order_q <= 64'd0;
            fault_info <= '0;
        end else if (wb_fire) begin
            order_q <= order_q + 64'd1;
        end else if (in_ready && fault_pending) begin
            fault_info.fault <= 1'b1;
            fault_info.fault_cause <= cause;
            fault_info.fault_pc <= completed.pc;
            fault_info.fault_instr_valid <= !completed.fetch_error;
            fault_info.fault_instr <= completed.fetch_error ? 32'b0 : completed.instr;
            fault_info.fault_addr <= fault_addr;
        end
    end

    // Sample before the retirement edge. Store lanes describe a prior MEM write.
    assign retire.retire_valid = wb_fire;
    assign retire.retire_order = order_q;
    assign retire.retire_pc = completed.pc;
    assign retire.retire_instr = completed.instr;
    assign retire.retire_next_pc = completed.next_pc;
    assign retire.retire_rd_we = wb_reg_write;
    assign retire.retire_rd_addr = wb_rd;
    assign retire.retire_rd_data = wb_data;
    assign retire.retire_mem_addr = completed.mem_addr;
    assign retire.retire_mem_rmask = wb_fire ? completed.mem_rmask : 4'b0;
    assign retire.retire_mem_wstrb = wb_fire ? completed.mem_wstrb : 4'b0;
    assign retire.retire_mem_rdata = completed.mem_rdata;
    assign retire.retire_mem_wdata = completed.mem_wdata;
endmodule
