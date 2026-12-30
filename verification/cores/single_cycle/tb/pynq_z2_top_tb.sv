`timescale 1ns/1ps

module pynq_z2_top_tb;
    import core_status_pkg::*;

    logic sysclk = 1'b0;
    logic btn_reset = 1'b1;
    logic [3:0] led;
    integer tests = 0;
    real expected_period = 100.0;
    realtime first_edge;
    logic [31:0] original_word0, original_word1;
    logic [31:0] expected_regs [1:31];
    logic [31:0] initialized_regs;

    always #4 sysclk = !sysclk;
    pynq_z2_top dut (.sysclk(sysclk), .btn_reset(btn_reset), .led(led));

    task automatic assert_led(input logic [3:0] expected_led, input string description);
        if (led !== expected_led)
            $fatal(1, "%s: LED=%b expected=%b", description, led, expected_led);
        tests = tests + 1;
        $display("PASS %0d: %s (LED=%b)", tests, description, led);
    endtask

    task automatic reset_board;
        btn_reset = 1'b1;
        #200;
        assert_led(4'b0000, "reset asserted, LEDs cleared");
        btn_reset = 1'b0;
        wait (dut.locked === 1'b1);
        // Observe synchronized deassertion. The first execution edge follows
        // the falling edge at which reset is observed low.
        wait (dut.cpu_rst === 1'b0);
        @(negedge dut.cpu_clk);
        assert_led(4'b1001, "clock locked and CPU running");
        if (dut.debug_pc !== 0 || dut.commit_valid !== 0)
            $fatal(1, "PC or trace was not reset");
    endtask

    // Each asynchronous reset source releases through its own three stages.
    always @(posedge dut.cpu_clk) begin : check_synchronizers
        logic [2:0] previous_button, previous_lock;
        logic button_released, lock_acquired;
        previous_button = dut.button_reset_pipe;
        previous_lock = dut.lock_reset_pipe;
        button_released = !btn_reset;
        lock_acquired = dut.locked;
        #1;
        if (button_released && !btn_reset &&
            dut.button_reset_pipe !== {previous_button[1:0], 1'b0})
            $fatal(1, "Button reset synchronizer release");
        if (lock_acquired && dut.locked &&
            dut.lock_reset_pipe !== {previous_lock[1:0], 1'b0})
            $fatal(1, "Lock reset synchronizer release");
    end

    task automatic verify_program;
        integer fixture, fields, count, scenario;
        logic [31:0] pc, instr, next_pc, wb, addr, wdata;
        logic valid, we, ren, wen;
        logic [4:0] rd;
        logic [3:0] strb, reason;
        fixture = $fopen("pynq_z2_self_test_expected.txt", "r");
        if (fixture == 0)
            $fatal(1, "Missing reference fixture");
        count = 0;
        initialized_regs = 0;
        while (!$feof(fixture)) begin
            fields = $fscanf(fixture, "%h %h %h %h %h %h %h %h %h %h %h %h %h %h\n",
                             scenario, pc, instr, next_pc, valid, we, rd, wb, ren, wen,
                             addr, wdata, strb, reason);
            if (fields != 14)
                $fatal(1, "Invalid reference row");
            if ({dut.debug_pc, dut.system.imem_rdata, dut.system.dmem_ren, dut.system.dmem_wen}
                !== {pc, instr, ren, wen})
                $fatal(1, "Pre-edge mismatch at %h", pc);
            if ((ren || wen) && dut.system.dmem_addr !== addr)
                $fatal(1, "Memory address mismatch at %h", pc);
            if (wen && {dut.system.dmem_wdata, dut.system.dmem_wstrb} !== {wdata, strb})
                $fatal(1, "Store mismatch at %h", pc);
            @(posedge dut.cpu_clk);
            #1;
            if ({dut.commit_valid, dut.debug_pc, dut.halted, dut.fault, dut.stop_reason}
                !== {valid, next_pc, (reason != 0), 1'b0, reason})
                $fatal(1, "Post-edge mismatch at %h", pc);
            if (valid) begin
                if ({dut.commit_pc, dut.commit_instr, dut.commit_next_pc,
                     dut.commit_reg_write, dut.commit_rd, dut.commit_wdata}
                    !== {pc, instr, next_pc, we, rd, wb})
                    $fatal(1, "Commit Trace mismatch at %h", pc);
                if (we) begin
                    expected_regs[rd] = wb;
                    initialized_regs[rd] = 1'b1;
                end
            end
            count = count + 1;
            $display("TRACE %0d pc=%h instr=%h valid=%b we=%b rd=%0d wb=%h next=%h reason=%0d",
                     count, pc, instr, valid, we, rd, wb, next_pc, reason);
            @(negedge dut.cpu_clk);
        end
        $fclose(fixture);
        if (count != 196)
            $fatal(1, "Expected 196 reference rows");
        for (integer r = 1; r < 32; r = r + 1)
            if (initialized_regs[r] && dut.system.core.rf.regs[r] !== expected_regs[r])
                $fatal(1, "Final RF x%0d mismatch", r);
        if ({dut.system.dmem.mem[0], dut.system.dmem.mem[1], dut.system.dmem.mem[10]}
            !== {32'hffff0301, 32'hffffffeb, 32'h600dcafe})
            $fatal(1, "Final DMEM signature mismatch");
        assert_led(4'b1010, "195 commits, expected EBREAK, final RF and DMEM signature");
        repeat (5) @(negedge dut.cpu_clk);
        assert_led(4'b1010, "PASS stays asserted");
    endtask

    task automatic wait_for_halt(input logic [3:0] expected_reason, input logic expected_fault);
        wait (dut.halted === 1'b1);
        @(negedge dut.cpu_clk);
        if ({dut.stop_reason, dut.fault} !== {expected_reason, expected_fault})
            $fatal(1, "Unexpected stop reason/fault");
        assert_led(4'b1100, "FAIL on stop without valid PASS signature");
        repeat (4) @(negedge dut.cpu_clk);
        assert_led(4'b1100, "FAIL remains asserted");
    endtask

    initial begin
        if ($test$plusargs("dump")) begin
            $dumpfile("pynq_z2_top_tb.vcd");
            $dumpvars(1, pynq_z2_top_tb);
            $dumpvars(1, dut);
        end
        if ($value$plusargs("period=%f", expected_period)) begin end
        #1;
        original_word0 = dut.system.imem.rom[0];
        original_word1 = dut.system.imem.rom[1];
        reset_board();
        fork
            begin
                @(posedge dut.cpu_clk);
                first_edge = $realtime;
                @(posedge dut.cpu_clk);
                if (($realtime - first_edge - expected_period > 0.1) ||
                    (first_edge + expected_period - $realtime > 0.1))
                    $fatal(1, "CPU clock period mismatch");
                $display("CPU clock period: %0.3f ns", $realtime - first_edge);
            end
            verify_program();
        join

        // Test the actual assembly failure routine by redirecting the
        // second word to fail (at 0x2e4), after initializing DMEM base.
        btn_reset = 1'b1;
        dut.system.imem.rom[1] = 32'h2e00006f;
        reset_board();
        wait_for_halt(STOP_EBREAK, 1'b0);
        if (dut.system.dmem.mem[10] !== 32'hbad00bad)
            $fatal(1, "FAIL signature did not reach memory");

        // Bare EBREAK, ECALL and illegal instruction must never signal PASS.
        btn_reset = 1'b1;
        dut.system.imem.rom[0] = 32'h00100073;
        reset_board();
        wait_for_halt(STOP_EBREAK, 1'b0);
        btn_reset = 1'b1;
        dut.system.imem.rom[0] = 32'h00000073;
        reset_board();
        wait_for_halt(STOP_ECALL, 1'b0);
        btn_reset = 1'b1;
        dut.system.imem.rom[0] = 32'h00000000;
        reset_board();
        wait_for_halt(STOP_ILLEGAL, 1'b1);

        // A hung program is reported by the board watchdog.
        btn_reset = 1'b1;
        dut.system.imem.rom[0] = 32'h0000006f;
        reset_board();
        wait (dut.timed_out === 1'b1);
        @(negedge dut.cpu_clk);
        if (dut.halted !== 0)
            $fatal(1, "Watchdog should not change CPU state");
        assert_led(4'b1100, "watchdog timeout on infinite loop");

        // Restore the genuine program and demonstrate restart after failure.
        btn_reset = 1'b1;
        dut.system.imem.rom[0] = original_word0;
        dut.system.imem.rom[1] = original_word1;
        reset_board();
        verify_program();
        $display("PASS: all %0d PYNQ-Z2 board checks passed.", tests);
        $finish;
    end

    initial begin
        #2000000;
        $fatal(1, "Board testbench timed out");
    end
endmodule
