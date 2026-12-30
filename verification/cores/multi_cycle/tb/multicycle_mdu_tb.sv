`timescale 1ns/1ps

module multicycle_mdu_tb;
    import mdu_op_pkg::*;
    logic clk = 0, rst_n = 0, start = 0;
    logic [2:0] op;
    logic [31:0] a, b;
    wire busy, done;
    wire [31:0] result;
    multicycle_mdu dut (.*);
    always #5 clk = ~clk;

    logic [31:0] previous = 0;
    logic [7:0] seen = 0;
    task automatic tick(input logic active, completed, input logic [31:0] expected);
        begin
            @(posedge clk);
            #1;
            if ({busy,done,result} !== {active,completed,expected} ||
                {dut.mul_busy,dut.div_busy} !== {active && !dut.select_div,active && dut.select_div} ||
                {dut.mul_done,dut.div_done} !== {completed && !dut.select_div,completed && dut.select_div})
                $fatal(1,"time %t busy/done/result %b/%b/%h expected %b/%b/%h",
                       $time,busy,done,result,active,completed,expected);
        end
    endtask

    task automatic request(input logic [2:0] kind, input logic [31:0] x, y, expected,
                           input integer latency, cancel);
        integer n;
        begin
            start = 1;
            op = kind;
            a = x;
            b = y;
            #1;
            if ({dut.div_start,dut.mul_start} !== {kind[2],!kind[2]})
                $fatal(1,"Incorrect dispatch %b",kind);
            tick(latency != 0,latency == 0,latency == 0 ? expected : previous);
            // Challenge the opposite unit on every busy edge, including completion.
            op = kind ^ 3'b111;
            a = ~x;
            b = 0;
            for (n=1; n<=latency; n++) begin
                if ({dut.div_start,dut.mul_start} !== 0) $fatal(1,"Accepted while busy");
                if (n == cancel) begin
                    rst_n = 0;
                    tick(0,0,0);
                    rst_n = 1;
                    start = 0;
                    repeat (35) tick(0,0,0);
                    n = latency;
                end else if (n == latency) tick(0,1,expected);
                else tick(1,0,previous);
            end
            previous = cancel == 0 ? expected : 0;
            if (cancel == 0) seen[kind] = 1;
        end
    endtask

    initial begin
        start = 1;
        op = MDU_DIV;
        a = 13;
        b = 0;
        tick(0,0,0);
        rst_n = 1;
        request(MDU_MUL,-13,3,-39,4,0);
        request(MDU_DIV,-13,3,-4,33,0);
        request(MDU_MULH,-13,-1,0,4,0);
        request(MDU_REM,-13,3,-1,33,0);
        request(MDU_MULHSU,-13,-1,-13,4,0);
        request(MDU_DIVU,32'hffffffff,3,32'h55555555,33,0);
        request(MDU_MULHU,-13,-1,-14,4,0);
        request(MDU_REMU,32'h80000001,32'h80000000,1,33,0);
        request(MDU_DIV,32'h80000000,-1,32'h80000000,0,0);
        request(MDU_REM,32'h80000000,-1,0,0,0);
        request(MDU_DIVU,13,0,-1,0,0);
        request(MDU_REMU,13,0,13,0,0);
        request(MDU_MUL,2,7,14,4,4);
        request(MDU_DIV,13,3,4,33,17);
        request(MDU_MUL,2,7,14,4,0);
        start = 0;
        repeat (5) tick(0,0,14);
        if (seen !== 8'hff) $fatal(1,"Missing operations");
        $display("PASS: multicycle_mdu dispatch, timing, result hold and reset");
        $finish;
    end
    initial #5000 $fatal(1,"MDU timeout");
endmodule
