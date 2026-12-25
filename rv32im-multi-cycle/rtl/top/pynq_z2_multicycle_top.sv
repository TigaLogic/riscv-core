`timescale 1ns/1ps

// PL-only board wrapper for the RV32IM multi-cycle System.
module pynq_z2_multicycle_top #(
    parameter IMEM_INIT_FILE = "pynq_z2_self_test.hex",
    parameter integer WATCHDOG_WIDTH = 16
) (
    input logic sysclk,
    input logic btn_reset,
    output logic [3:0] led = 4'b0000
);
    import control_pkg::*;

    localparam logic [31:0] PASS_SIGNATURE = 32'h600d_cafe;

    logic cpu_clk, locked;
    (* ASYNC_REG = "TRUE" *) logic [2:0] button_reset_pipe = 3'b111;
    (* ASYNC_REG = "TRUE" *) logic [2:0] lock_reset_pipe = 3'b111;
    logic cpu_rst_n = 1'b0;
    fault_t fault_info;
    debug_t debug_info; // unused, but Icarus 11 cannot leave a struct port open
    retire_t retire;
    logic rd_write_q;
    logic [4:0] rd_addr_q;
    logic [31:0] rd_data_q;
    logic signature_match, timed_out, passed;
    logic [WATCHDOG_WIDTH-1:0] watchdog;

    // The button resets only the CPU. The clock keeps running, so a press
    // cannot produce a clock glitch at the block RAMs.
    pynq_z2_multicycle_clk_wiz clocking_unit (
        .clk_in1(sysclk), .clk_out1(cpu_clk), .locked(locked)
    );

    // Assert each source asynchronously and release it synchronously.
    always_ff @(posedge cpu_clk or posedge btn_reset) begin
        if (btn_reset) button_reset_pipe <= 3'b111;
        else button_reset_pipe <= {button_reset_pipe[1:0], 1'b0};
    end
    always_ff @(posedge cpu_clk or negedge locked) begin
        if (!locked) lock_reset_pipe <= 3'b111;
        else lock_reset_pipe <= {lock_reset_pipe[1:0], 1'b0};
    end

    // The CPU sees only this synchronous register, never an asynchronous edge.
    always_ff @(posedge cpu_clk)
        cpu_rst_n <= !(button_reset_pipe[2] || lock_reset_pipe[2]);

    rv32im_multicycle_system #(
        .ENABLE_M(1'b1), .IMEM_INIT_FILE(IMEM_INIT_FILE)
    ) system (
        .clk(cpu_clk), .rst_n(cpu_rst_n),
        .fault_info(fault_info), .debug_info(debug_info), .retire(retire)
    );

    // Register the late retirement bus before comparing it. EBREAK needs
    // three more cycles to stop, so the signature result is always ready.
    always_ff @(posedge cpu_clk) begin
        rd_addr_q <= retire.retire_rd_addr;
        rd_data_q <= retire.retire_rd_data;
        if (!cpu_rst_n) begin
            rd_write_q <= 1'b0;
            signature_match <= 1'b0;
            watchdog <= '0;
            timed_out <= 1'b0;
        end else begin
            rd_write_q <= retire.retire_valid && retire.retire_rd_we;
            if (rd_write_q && rd_addr_q == 5'd31)
                signature_match <= (rd_data_q == PASS_SIGNATURE);
            if (!fault_info.fault && !timed_out) begin
                watchdog <= watchdog + 1'b1;
                if (&watchdog) timed_out <= 1'b1;
            end
        end
    end

    // Every stop is recorded as a fault. Only EBREAK can end a passing test.
    assign passed = fault_info.fault && fault_info.fault_cause == EBREAK &&
                    signature_match && !timed_out;
    always_ff @(posedge cpu_clk) begin
        if (!cpu_rst_n) led <= 4'b0000;
        else begin
            led[0] <= !fault_info.fault && !timed_out;
            led[1] <= passed;
            led[2] <= timed_out || (fault_info.fault && !passed);
            led[3] <= 1'b1;
        end
    end
endmodule
