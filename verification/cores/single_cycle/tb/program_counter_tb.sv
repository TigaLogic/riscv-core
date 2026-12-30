`timescale 1ns/1ps

module program_counter_tb;
    localparam logic [31:0] RELOCATED_RESET_VECTOR = 32'h8123_4560;

    logic clk = 1'b0;
    logic rst = 1'b0;
    logic pc_en = 1'b0;
    logic [31:0] next_pc = 32'h0000_0000;
    logic [31:0] pc_default, pc_relocated;

    logic [31:0] previous_default, previous_relocated;
    integer checks = 0;

    always #5 clk = ~clk;

    program_counter dut (
        .clk(clk), .rst(rst), .pc_en(pc_en),
        .next_pc(next_pc), .pc(pc_default)
    );

    program_counter #(
        .RESET_VECTOR(RELOCATED_RESET_VECTOR)
    ) dut_relocated (
        .clk(clk), .rst(rst), .pc_en(pc_en),
        .next_pc(next_pc), .pc(pc_relocated)
    );

    task automatic check_pc(
        input logic [31:0] expected_default,
        input logic [31:0] expected_relocated,
        input string description
    );
        if (pc_default !== expected_default || pc_relocated !== expected_relocated)
            $fatal(1, "%s: expected default=%h relocated=%h, got default=%h relocated=%h",
                   description, expected_default, expected_relocated,
                   pc_default, pc_relocated);

        checks = checks + 1;
        $display("PASS %02d: %s (default=%h relocated=%h)",
                 checks, description, pc_default, pc_relocated);
    endtask

    // Drive inputs away from the active edge. Check the old value before the
    // rising edge and the explicitly expected value after the NBA update.
    task automatic exercise_cycle(
        input logic        reset_value,
        input logic        enable_value,
        input logic [31:0] input_value,
        input logic [31:0] expected_default,
        input logic [31:0] expected_relocated,
        input string description
    );
        @(negedge clk);
        #1;
        rst = reset_value;
        pc_en = enable_value;
        next_pc = input_value;
        #1;
        check_pc(previous_default, previous_relocated,
                 {description, " before rising edge"});

        @(posedge clk);
        #1;
        check_pc(expected_default, expected_relocated,
                 {description, " after rising edge"});
        previous_default = expected_default;
        previous_relocated = expected_relocated;
    endtask

    // Fail explicitly if the clock or test sequence stops unexpectedly.
    initial begin
        #1000;
        $fatal(1, "Program counter testbench timed out");
    end

    initial begin
        if ($test$plusargs("dump")) begin
            $dumpfile("program_counter_tb.vcd");
            $dumpvars(0, program_counter_tb);
        end

        // Establish both reset values on a rising edge with enable low.
        rst = 1'b1;
        pc_en = 1'b0;
        next_pc = 32'hDEAD_BEEF;
        @(posedge clk);
        #1;
        check_pc(32'h0000_0000, RELOCATED_RESET_VECTOR, "initial reset");
        previous_default = 32'h0000_0000;
        previous_relocated = RELOCATED_RESET_VECTOR;

        exercise_cycle(1, 1, 32'hDEAD_BEEF, 32'h0000_0000,
                       RELOCATED_RESET_VECTOR, "reset priority over enable");
        exercise_cycle(0, 0, 32'h1234_5678, 32'h0000_0000,
                       RELOCATED_RESET_VECTOR, "hold after reset release");
        exercise_cycle(0, 1, 32'h0000_0004, 32'h0000_0004,
                       32'h0000_0004, "first enabled update");
        exercise_cycle(0, 1, 32'h1234_5678, 32'h1234_5678,
                       32'h1234_5678, "arbitrary external next PC");
        exercise_cycle(0, 0, 32'hFFFF_FFF0, 32'h1234_5678,
                       32'h1234_5678, "disabled update");
        exercise_cycle(0, 0, 32'h0000_2000, 32'h1234_5678,
                       32'h1234_5678, "hold across consecutive cycles");
        exercise_cycle(0, 1, 32'hFFFF_FFFF, 32'hFFFF_FFFF,
                       32'hFFFF_FFFF, "re-enable with all bits set");
        exercise_cycle(0, 1, 32'h0000_0000, 32'h0000_0000,
                       32'h0000_0000, "enabled update to zero");
        exercise_cycle(0, 1, 32'h8000_0003, 32'h8000_0003,
                       32'h8000_0003, "unmodified external misaligned address");

        // Assert synchronous reset while the clock is high and PC is nonzero.
        #1;
        rst = 1'b1;
        pc_en = 1'b1;
        next_pc = 32'hCAFE_BABE;
        #1;
        check_pc(32'h8000_0003, 32'h8000_0003, "reset assertion while clock high");
        @(negedge clk);
        #1;
        check_pc(32'h8000_0003, 32'h8000_0003, "reset at falling edge");
        @(posedge clk);
        #1;
        check_pc(32'h0000_0000, RELOCATED_RESET_VECTOR, "synchronous reset with enable");
        previous_default = 32'h0000_0000;
        previous_relocated = RELOCATED_RESET_VECTOR;

        exercise_cycle(1, 0, 32'hA5A5_5A5A, 32'h0000_0000,
                       RELOCATED_RESET_VECTOR, "reset held across cycles");
        exercise_cycle(0, 1, 32'hA5A5_5A5A, 32'hA5A5_5A5A,
                       32'hA5A5_5A5A, "update after reset release");

        // Change the enabled next PC during the high clock phase. Neither a
        // transparent register nor a falling-edge update may pass these checks.
        #1;
        next_pc = 32'h0000_0100;
        #1;
        check_pc(32'hA5A5_5A5A, 32'hA5A5_5A5A, "next PC changes while clock high");
        @(negedge clk);
        #1;
        check_pc(32'hA5A5_5A5A, 32'hA5A5_5A5A, "enabled input at falling edge");
        @(posedge clk);
        #1;
        check_pc(32'h0000_0100, 32'h0000_0100, "enabled input at rising edge");
        previous_default = 32'h0000_0100;
        previous_relocated = 32'h0000_0100;

        exercise_cycle(1, 0, 32'hFFFF_FFFC, 32'h0000_0000,
                       RELOCATED_RESET_VECTOR, "reset while disabled and nonzero");
        exercise_cycle(0, 0, 32'h0000_0004, 32'h0000_0000,
                       RELOCATED_RESET_VECTOR, "final disabled hold");

        if (checks != 33)
            $fatal(1, "Expected 33 checks, executed %0d", checks);
        $display("PASS: all %0d program counter checks passed.", checks);
        $finish;
    end
endmodule
