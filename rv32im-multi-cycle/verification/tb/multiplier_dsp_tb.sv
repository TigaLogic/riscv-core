`timescale 1ns/1ps

module multiplier_dsp_tb;
    import mdu_op_pkg::*;
    logic clk = 0, rst_n = 0, start = 0;
    logic [2:0] op;
    logic [31:0] a, b;
    wire busy, done;
    wire [31:0] result;
    multiplier_dsp dut (.*);
    always #5 clk = ~clk;

    logic [31:0] corners [0:9];
    logic [31:0] previous = 0, seed = 32'h09c0ffee;
    integer completed = 0;

    // A single full-width multiply modulo 2^64, independent of the RTL split.
    function automatic logic [31:0] reference(
        input logic [2:0] kind, input logic [31:0] x, y
    );
        logic signed [63:0] lhs, rhs, full;
        begin
            lhs = $signed({32'b0,x});
            rhs = $signed({32'b0,y});
            case (kind)
                MDU_MULH: begin
                    lhs = $signed(x);
                    rhs = $signed(y);
                end
                MDU_MULHSU: lhs = $signed(x);
                default: ; // Low bits and MULHU use the unsigned product.
            endcase
            full = lhs * rhs;
            reference = kind == MDU_MUL ? full[31:0] : full[63:32];
        end
    endfunction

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
            if ({busy,done,result} !== {exp_busy,exp_done,expected})
                $fatal(1,"case=%0d time=%t busy/done/result=%b/%b/%h expected=%b/%b/%h",
                       completed,$time,busy,done,result,exp_busy,exp_done,expected);
        end
    endtask

    task automatic multiply(input logic [2:0] kind, input logic [31:0] x, y,
                            input integer cancel_edge);
        logic [31:0] expected;
        integer edge_id;
        begin
            expected = reference(kind,x,y);
            start = 1;
            op = kind;
            a = x;
            b = y;
            sample(1,0,previous); // E0, also checks reissue immediately after done
            for (edge_id=1; edge_id<=4; edge_id++) begin
                // Change every input after acceptance. Alternate extra requests
                // so each busy edge sees an isolated pulse across the suite.
                start = (edge_id[0] == completed[0]);
                op = kind ^ 3'b011;
                a = ~x;
                b = ~y;
                if (cancel_edge == edge_id) begin
                    rst_n = 0;
                    sample(0,0,0);
                    previous = 0;
                    rst_n = 1;
                    start = 0;
                    repeat (5) sample(0,0,0);
                    edge_id = 4;
                end else if (edge_id < 4) sample(1,0,previous);
                else sample(0,1,expected);
            end
            if (cancel_edge == 0) begin
                previous = expected;
                completed++;
            end
        end
    endtask

    logic [2:0] mode;
    integer i, j;
    logic [31:0] x;
    initial begin
        corners[0] = 0;
        corners[1] = 1;
        corners[2] = 32'hffffffff;
        corners[3] = 32'h80000000;
        corners[4] = 32'h7fffffff;
        corners[5] = 32'h0000ffff;
        corners[6] = 32'h00010000;
        corners[7] = 32'hffff0000;
        corners[8] = 32'haaaaaaaa;
        corners[9] = 32'h55555555;
        start = 1;
        sample(0,0,0);
        rst_n = 1;
        op = MDU_DIV;
        sample(0,0,0);
        start = 0;
        sample(0,0,0);
        for (mode=0; mode<4; mode++) begin
            for (i=0; i<10; i++)
                for (j=0; j<10; j++)
                    multiply(mode,corners[i],corners[j],0);
            for (i=0; i<1024; i++) begin
                x = random_word(seed);
                seed = random_word(x);
                multiply(mode,x,seed,0);
            end
            multiply(mode,32'h80000000,32'hffffffff,mode+1);
        end
        multiply(MDU_MULHU,32'hffffffff,32'hffffffff,0);
        start = 0;
        repeat (6) sample(0,0,32'hfffffffe);
        if (completed != 4497) $fatal(1,"Incomplete coverage");
        $display("PASS: multiplier_dsp 4 operations, 400 directed, 4096 random, 4 reset cancellations");
        $finish;
    end
    initial #300000 $fatal(1,"Multiplier timeout");
endmodule
