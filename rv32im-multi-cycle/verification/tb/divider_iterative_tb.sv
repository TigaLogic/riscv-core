`timescale 1ns/1ps

module divider_iterative_tb;
    import mdu_op_pkg::*;
    logic clk = 0, rst_n = 0, start = 0;
    logic [2:0] op;
    logic [31:0] a, b;
    wire busy, done;
    wire [31:0] result;
    divider_iterative dut (.*);
    always #5 clk = ~clk;

    logic [31:0] corners [0:9];
    logic [31:0] previous = 0, seed = 32'h10c0ffee;
    integer normal = 0, early = 0, canceled = 0;
    integer step_id;

    function automatic logic [31:0] random_word(input logic [31:0] value);
        logic [31:0] t;
        begin
            t = value ^ (value << 13);
            t = t ^ (t >> 17);
            random_word = t ^ (t << 5);
        end
    endfunction

    task automatic sample(input logic exp_busy, exp_done, input logic [31:0] expected);
        begin
            @(posedge clk);
            #1;
            if ({busy, done, result} !== {exp_busy, exp_done, expected})
                $fatal(1,"time=%t E%0d busy/done/result=%b/%b/%h expected=%b/%b/%h",
                       $time,step_id,busy,done,result,exp_busy,exp_done,expected);
        end
    endtask

    task automatic divide(input logic [2:0] kind, input logic [31:0] x, y,
                          input integer cancel_edge);
        logic signed [63:0] lhs, rhs;
        logic [31:0] expected, dividend_mag, divisor_mag, prefix, partial_q, partial_r;
        logic is_rem, negative;
        integer last_edge;
        begin
            lhs = $signed({32'b0,x});
            rhs = $signed({32'b0,y});
            if (kind == MDU_DIV || kind == MDU_REM) begin
                lhs = $signed(x);
                rhs = $signed(y);
            end
            is_rem = kind == MDU_REM || kind == MDU_REMU;
            negative = is_rem ? lhs < 0 : (lhs < 0) != (rhs < 0);
            dividend_mag = lhs < 0 ? -lhs : lhs;
            divisor_mag = rhs < 0 ? -rhs : rhs;
            // The widened signed reference can represent +2147483648.
            if (rhs == 0) expected = is_rem ? x : 32'hffffffff;
            else if (is_rem) expected = lhs % rhs;
            else expected = lhs / rhs;

            op = kind;
            a = x;
            b = y;
            start = 1;
            step_id = 0;
            if (rhs == 0 || (lhs == -64'sd2147483648 && rhs == -1)) begin
                sample(0,1,expected);
                previous = expected;
                early++;
            end else begin
                sample(1,0,previous);
                last_edge = cancel_edge == 0 ? 33 : cancel_edge;
                for (step_id=1; step_id<=last_edge; step_id++) begin
                    // Alternate extra requests, including divide-by-zero on E33.
                    start = step_id[0] == normal[0];
                    op = kind ^ 3'b011;
                    a = ~x;
                    b = 0;
                    if (step_id == cancel_edge) begin
                        rst_n = 0;
                        start = 1;
                        sample(0,0,0);
                        rst_n = 1;
                        start = 0;
                        previous = 0;
                        repeat (35) sample(0,0,0);
                        canceled++;
                    end else if (step_id <= 32) begin
                        sample(1,0,previous);
                        // Divide the consumed prefix independently at each edge.
                        prefix = dividend_mag >> (32-step_id);
                        partial_q = (dividend_mag << step_id) | (prefix / divisor_mag);
                        partial_r = prefix % divisor_mag;
                        if ({dut.iterations,dut.divisor,dut.select_rem,dut.negate,
                             dut.quotient,dut.remainder} !==
                            {step_id[5:0],divisor_mag,is_rem,negative,partial_q,1'b0,partial_r})
                            $fatal(1,"E%0d op=%b a=%h b=%h Q=%h R=%h expected=%h/%h",
                                   step_id,kind,x,y,dut.quotient,dut.remainder,partial_q,partial_r);
                    end else begin
                        sample(0,1,expected);
                        previous = expected;
                        normal++;
                    end
                end
            end
        end
    endtask

    logic [2:0] mode;
    logic [31:0] x;
    integer i, j;
    initial begin
        corners[0] = 0;
        corners[1] = 1;
        corners[2] = 32'hffffffff;
        corners[3] = 32'h80000000;
        corners[4] = 32'h7fffffff;
        corners[5] = 13;
        corners[6] = -13;
        corners[7] = 3;
        corners[8] = -3;
        corners[9] = 32'h80000001;
        start = 1;
        op = MDU_DIV;
        a = 1;
        b = 0;
        sample(0,0,0);
        rst_n = 1;
        op = MDU_MUL;
        sample(0,0,0);
        for (mode=MDU_DIV; mode[2]; mode++) begin
            for (i=0; i<10; i++)
                for (j=0; j<10; j++)
                    divide(mode,corners[i],corners[j],0);
            for (i=0; i<1024; i++) begin
                x = random_word(seed);
                seed = random_word(x);
                divide(mode,x,seed,0);
            end
        end
        if (normal != 4454 || early != 42) $fatal(1,"normal=%0d early=%0d",normal,early);
        divide(MDU_DIV,-13,3,1);
        divide(MDU_DIVU,32'hffffffff,3,16);
        divide(MDU_REM,13,-3,32);
        divide(MDU_REMU,13,3,33);
        divide(MDU_DIV,-13,3,0);
        divide(MDU_REM,-13,0,0);
        start = 0;
        repeat (3) sample(0,0,-13);
        if (canceled != 4) $fatal(1,"Missing cancellations");
        $display("PASS: divider_iterative 4 operations, 400 directed, 4096 random, 4 reset cancellations");
        $finish;
    end
    initial #2000000 $fatal(1,"Divider timeout");
endmodule
