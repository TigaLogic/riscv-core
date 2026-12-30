`timescale 1ns/1ps

// Bare-metal PL-only board wrapper. The validated core and Harvard memories
// retain their existing interfaces and single-cycle behavior.
module pynq_z2_top #(
    parameter IMEM_INIT_FILE = "pynq_z2_self_test.hex"
) (
    input  logic       sysclk,
    input  logic       btn_reset,
    output logic [3:0] led
);
    import core_status_pkg::*;

    localparam logic [31:0] PASS_SIGNATURE = 32'h600d_cafe;

    logic cpu_clk, locked, cpu_rst;
    (* ASYNC_REG = "TRUE" *) logic [2:0] button_reset_pipe = 3'b111;
    (* ASYNC_REG = "TRUE" *) logic [2:0] lock_reset_pipe = 3'b111;
    logic halted, fault, commit_valid, commit_reg_write;
    logic [3:0] stop_reason;
    logic [31:0] debug_pc, commit_pc, commit_instr, commit_next_pc, commit_wdata;
    logic [4:0] commit_rd;
    logic signature_match;
    logic [11:0] watchdog;
    logic timed_out;

    pynq_z2_clk_wiz clocking_unit (
        .clk_in1(sysclk), .reset(btn_reset), .clk_out1(cpu_clk), .locked(locked)
    );

    // Synchronize the two asynchronous reset sources independently.
    // Combining their synchronized outputs avoids a multi-input LUT on
    // the asynchronous preset pins of the synchronizers.
    always_ff @(posedge cpu_clk or posedge btn_reset) begin
        if (btn_reset)
            button_reset_pipe <= 3'b111;
        else
            button_reset_pipe <= {button_reset_pipe[1:0], 1'b0};
    end

    always_ff @(posedge cpu_clk or negedge locked) begin
        if (!locked)
            lock_reset_pipe <= 3'b111;
        else
            lock_reset_pipe <= {lock_reset_pipe[1:0], 1'b0};
    end

    assign cpu_rst = button_reset_pipe[2] || lock_reset_pipe[2];

    rv32im_system_top #(
        .IMEM_INIT_FILE(IMEM_INIT_FILE), .DMEM_BASE_ADDR(32'h0000_1000)
    ) system (
        .clk(cpu_clk), .rst(cpu_rst), .halted(halted), .fault(fault),
        .stop_reason(stop_reason), .debug_pc(debug_pc), .commit_valid(commit_valid),
        .commit_pc(commit_pc), .commit_instr(commit_instr), .commit_next_pc(commit_next_pc),
        .commit_reg_write(commit_reg_write), .commit_rd(commit_rd), .commit_wdata(commit_wdata)
    );

    // The program writes its final memory signature into x31. Only a
    // successful architectural write qualifies the signature.
    always_ff @(posedge cpu_clk) begin
        if (cpu_rst) begin
            signature_match <= 1'b0;
            watchdog <= '0;
            timed_out <= 1'b0;
        end else begin
            if (commit_valid && commit_reg_write && commit_rd == 5'd31)
                signature_match <= (commit_wdata == PASS_SIGNATURE);
            if (!halted && !timed_out) begin
                watchdog <= watchdog + 1'b1;
                if (&watchdog)
                    timed_out <= 1'b1;
            end
        end
    end

    // Signals are observed by human-operated LEDs, with no receiving clock.
    assign led[3] = !cpu_rst;
    assign led[0] = !cpu_rst && !halted && !timed_out;
    assign led[1] = !cpu_rst && halted && !fault && stop_reason == STOP_EBREAK
                     && signature_match && !timed_out;
    assign led[2] = !cpu_rst && (timed_out || (halted && !led[1]));
endmodule
