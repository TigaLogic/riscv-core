`timescale 1ns/1ps

module pynq_z2_pipeline_top_tb;
    import control_pkg::*;

    localparam integer MAX_ROWS = 1024;
    localparam logic [31:0] EBREAK_WORD = 32'h0010_0073, ECALL_WORD = 32'h0000_0073;

    logic sysclk = 0, btn_reset = 1;
    logic [3:0] led;
    integer checks = 0, traced = 0;
    real expected_period = 20.0;
    realtime edge_time;

    // cycles, pc, instr, next_pc, rd_we, rd, value, addr, rmask, wmask, rdata, wdata
    // The cycle column belongs to the multi-cycle core and is not compared.
    logic [383:0] rows [0:MAX_ROWS-1];
    integer commits, row, cycles, run_cycles = 0;
    bit trace_on = 0, stopped;
    logic [31:0] saved [0:3];

    always #4 sysclk = !sysclk;
    pynq_z2_pipeline_top dut (.sysclk(sysclk), .btn_reset(btn_reset), .led(led));

    function automatic logic [31:0] field(input integer index, column);
        return rows[index][(11-column)*32 +: 32];
    endfunction

    function automatic logic [31:0] lanes(input logic [3:0] mask);
        return {{8{mask[3]}},{8{mask[2]}},{8{mask[1]}},{8{mask[0]}}};
    endfunction

    task automatic expect_led(input logic [3:0] value, input string what);
        if (led !== value) $fatal(1,"%s: LED=%b expected=%b",what,led,value);
        checks++;
        $display("CHECK %0d: %s (LED=%b)",checks,what,led);
    endtask

    // Sample the retirement bus before the edge that commits it.
    always @(posedge dut.cpu_clk) begin
        if (dut.cpu_rst_n !== 1'b1) begin
            row = 1;
            cycles = 0;
            stopped = 0;
        end else if (trace_on && !stopped) begin
            cycles++;
            if (dut.retire.retire_valid) begin
                if (row > commits ||
                    {dut.retire.retire_pc,dut.retire.retire_instr,dut.retire.retire_next_pc,
                     dut.retire.retire_rd_we,dut.retire.retire_rd_addr,dut.retire.retire_rd_data,
                     dut.retire.retire_mem_rmask,dut.retire.retire_mem_wstrb} !==
                    {field(row,1),field(row,2),field(row,3),
                     1'(field(row,4)),5'(field(row,5)),field(row,6),
                     4'(field(row,8)),4'(field(row,9))} ||
                    dut.retire.retire_order !== 64'(row-1) ||
                    ((field(row,8) | field(row,9)) != 0 && dut.retire.retire_mem_addr !== field(row,7)) ||
                    ((dut.retire.retire_mem_rdata ^ field(row,10)) & lanes(4'(field(row,8)))) !== 0 ||
                    ((dut.retire.retire_mem_wdata ^ field(row,11)) & lanes(4'(field(row,9)))) !== 0)
                    $fatal(1,"Commit %0d pc=%h instr=%h expected pc=%h",
                           row,dut.retire.retire_pc,dut.retire.retire_instr,field(row,1));
                row++;
                traced++;
            end else if (dut.fault_info.fault) begin
                // The fault is visible one cycle after its deciding edge.
                if (row != commits + 1 ||
                    dut.fault_info.fault_pc !== field(row,1) ||
                    dut.fault_info.fault_instr !== field(row,2) ||
                    32'(dut.fault_info.fault_cause) !== field(row,6))
                    $fatal(1,"Stop row=%0d cycles=%0d pc=%h cause=%0d",row,cycles,
                           dut.fault_info.fault_pc,dut.fault_info.fault_cause);
                // The same program must take the same time in every run.
                if (run_cycles != 0 && cycles != run_cycles)
                    $fatal(1,"Run took %0d cycles, before %0d",cycles,run_cycles);
                run_cycles = cycles;
                stopped = 1;
            end
        end
    end

    // Any press must hold the CPU in reset through a synchronous release.
    task automatic press(input realtime width);
        btn_reset = 1;
        #(width);
        repeat (6) @(negedge dut.cpu_clk);
        if (dut.cpu_rst_n !== 0) $fatal(1,"CPU not in reset");
        expect_led(4'b0000,"reset, LEDs off");
    endtask

    task automatic release_button;
        #3.3 btn_reset = 0; // unrelated to either clock edge
        wait (dut.locked === 1);
        for (integer n = 0; dut.cpu_rst_n !== 1; n++) begin
            if (n > 6) $fatal(1,"Reset did not release");
            @(negedge dut.cpu_clk);
        end
        if (dut.system.i_req_pc !== 0) $fatal(1,"PC not reset");
        repeat (2) @(negedge dut.cpu_clk);
        expect_led(4'b1001,"CPU running");
    endtask

    task automatic run_self_test(input string what);
        trace_on = 1;
        release_button();
        wait (stopped);
        repeat (3) @(negedge dut.cpu_clk);
        if (dut.system.dmem.ram.mem[10] !== 32'h600d_cafe || dut.system.core.decode.rf.regs[31] !== 32'h600d_cafe)
            $fatal(1,"Missing signature");
        expect_led(4'b1010,what);
        repeat (50) @(negedge dut.cpu_clk);
        expect_led(4'b1010,"PASS stays on");
        trace_on = 0;
    endtask

    task automatic expect_failure(input fault_cause_t cause, input string what);
        release_button();
        wait (dut.fault_info.fault === 1);
        repeat (3) @(negedge dut.cpu_clk);
        if (dut.fault_info.fault_cause !== cause) $fatal(1,"%s: cause %0d",what,dut.fault_info.fault_cause);
        expect_led(4'b1100,what);
        repeat (50) @(negedge dut.cpu_clk);
        expect_led(4'b1100,"FAIL stays on");
        press(100);
    endtask

    task automatic patch(input logic [31:0] w0, w1, w2, w3);
        dut.system.imem.rom.mem[0] = w0; dut.system.imem.rom.mem[1] = w1;
        dut.system.imem.rom.mem[2] = w2; dut.system.imem.rom.mem[3] = w3;
    endtask

    initial begin
        if ($value$plusargs("period=%f",expected_period)) begin end
        $readmemh("expected.hex",rows);
        commits = field(0,0);
        #1 if (led !== 0) $fatal(1,"LEDs not off after configuration");
        for (integer i = 0; i < 4; i++) saved[i] = dut.system.imem.rom.mem[i];
        wait (dut.locked === 1);
        press(100);
        @(posedge dut.cpu_clk) edge_time = $realtime;
        repeat (10) @(posedge dut.cpu_clk);
        edge_time = ($realtime - edge_time) / 10;
        if (edge_time > expected_period + 0.01 || edge_time < expected_period - 0.01)
            $fatal(1,"CPU period %0.3f",edge_time);
        $display("CPU clock period: %0.3f ns",edge_time);

        run_self_test("self-test passed");

        // The clock must keep running while the button is held.
        press(100);
        fork
            begin repeat (20) @(posedge dut.cpu_clk); end
            begin #(expected_period * 25) $fatal(1,"Clock stopped during reset"); end
        join_any
        disable fork;

        // Restart from an arbitrary point, with a bouncing contact.
        release_button();
        #7777;
        for (integer i = 1; i < 6; i++) begin
            btn_reset = 1; #(i*3.7);
            btn_reset = 0; #(i*5.3);
        end
        press(100);
        run_self_test("self-test passed after restart");

        // Loss of lock resets the CPU without the button.
        force dut.locked = 1'b0;
        repeat (6) @(negedge dut.cpu_clk);
        if (dut.cpu_rst_n !== 0) $fatal(1,"Lost lock did not reset the CPU");
        expect_led(4'b0000,"lost lock, LEDs off");
        // XSim keeps the last forced value until the IP output next changes.
        force dut.locked = 1'b1;
        release dut.locked;
        btn_reset = 1;
        press(100);

        patch(saved[0],field(0,1),saved[2],saved[3]);
        expect_failure(EBREAK,"self-test failure routine");
        if (dut.system.dmem.ram.mem[10] !== 32'hbad0_0bad) $fatal(1,"Missing failure signature");
        patch(EBREAK_WORD,0,0,0);
        expect_failure(EBREAK,"EBREAK without signature");
        patch(ECALL_WORD,0,0,0);
        expect_failure(ECALL,"ECALL");
        patch(0,0,0,0);
        expect_failure(ILLEGAL_INSTR,"illegal instruction");
        patch(32'h600d_dfb7,32'hafef_8f93,ECALL_WORD,0); // x31 = 600dcafe, wrong stop
        expect_failure(ECALL,"signature with ECALL");
        patch(32'h600d_dfb7,32'hafef_8f93,32'h001f_8f93,EBREAK_WORD); // signature + 1
        expect_failure(EBREAK,"overwritten signature");

        // Immediate commit-to-EBREAK spacing must still see the signature.
        patch(32'h600d_dfb7,32'hafef_8f93,EBREAK_WORD,0);
        release_button();
        wait (dut.fault_info.fault === 1);
        repeat (2) @(negedge dut.cpu_clk);
        expect_led(4'b1010,"signature followed by EBREAK");
        press(100);

        patch(32'h0000_006f,0,0,0);
        release_button();
        wait (dut.timed_out === 1);
        repeat (2) @(negedge dut.cpu_clk);
        if (dut.fault_info.fault !== 0) $fatal(1,"Watchdog changed CPU state");
        expect_led(4'b1100,"watchdog timeout");
        press(100);

        patch(saved[0],saved[1],saved[2],saved[3]);
        run_self_test("self-test passed after failures");
        if (traced != 3*commits) $fatal(1,"Traced %0d commits",traced);
        $display("PASS: pynq_z2_pipeline_top %0d LED checks, %0d traced commits, %0d cycles per run",
                 checks,traced,run_cycles);
        $finish;
    end
    initial #5000000 $fatal(1,"Board testbench timeout");
endmodule
