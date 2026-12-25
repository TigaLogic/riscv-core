`timescale 1ns/1ps

// Run the genuine ROM image on the routed netlist, using only board pins.
module pynq_z2_multicycle_netlist_tb;
    logic sysclk = 0, btn_reset = 0;
    wire [3:0] led;
    always #4 sysclk = !sysclk;
    pynq_z2_multicycle_top dut (.sysclk(sysclk), .btn_reset(btn_reset), .led(led));

    task automatic finish_test(input string what);
        wait (led === 4'b1001);
        wait (led !== 4'b1001);
        #1000 if (led !== 4'b1010) $fatal(1,"%s: LED=%b",what,led);
        $display("CHECK: %s (LED=%b)",what,led);
    endtask

    initial begin
        finish_test("power-up self-test");
        btn_reset = 1;
        #500 if (led !== 4'b0000) $fatal(1,"Reset LED=%b",led);
        btn_reset = 0;
        #10000 btn_reset = 1; // interrupt a running program
        #333 btn_reset = 0;
        finish_test("self-test after button restart");
        $display("PASS: routed netlist board self-test");
        $finish;
    end
    initial #1000000 $fatal(1,"Netlist timeout LED=%b",led);
endmodule
