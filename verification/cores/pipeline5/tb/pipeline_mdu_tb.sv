`timescale 1ns/1ps

// One operation in flight, as execution_control guarantees.
module pipeline_mdu_tb;
    logic clk = 0, rst_n = 0, flush = 0, in_valid = 0, out_ready = 0;
    logic [2:0] op = 0;
    logic [31:0] a = 0, b = 0;
    wire in_ready, out_valid;
    wire [31:0] result;
    pipeline_mdu dut (.*);     // default DIV_STEPS, the core configuration
    always #5 clk = ~clk;

    function automatic logic [31:0] reference(input logic [2:0] kind, input logic [31:0] x, y);
        logic signed [63:0] lhs, rhs, full;
        begin
            lhs = kind == 1 || kind == 2 || kind == 4 || kind == 6 ? $signed(x) : $signed({32'b0,x});
            rhs = kind == 1 || kind == 4 || kind == 6 ? $signed(y) : $signed({32'b0,y});
            case (kind)
                0: full = lhs * rhs;
                1, 2, 3: full = (lhs * rhs) >>> 32;
                4, 5: full = y == 0 ? -1 : lhs / rhs;
                default: full = y == 0 ? lhs : lhs % rhs;
            endcase
            reference = full[31:0];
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

    integer completed = 0, cancelled = 0;

    // hold: cycles the result is refused. cancel: edge after acceptance, or 0.
    task automatic run(input logic [2:0] kind, input logic [31:0] x, y,
                       input integer hold, cancel, input logic by_reset);
        logic [31:0] expected;
        integer latency, i;
        begin
            expected = reference(kind,x,y);
            latency = !kind[2] ? 3 : y == 0 ? 2 : 19;
            in_valid = 1;
            op = kind;
            a = x;
            b = y;
            out_ready = 0;
            @(posedge clk);
            if ({in_ready,out_valid} !== 2'b10) $fatal(1,"accept op=%0d",kind);
            @(negedge clk);
            in_valid = 0;
            op = ~kind;
            a = ~x;
            b = ~y;
            for (i=1; i<=latency+hold; i++) begin
                if (i == cancel) begin
                    flush = !by_reset;
                    rst_n = !by_reset;
                    @(posedge clk);
                    if (out_valid !== 0) $fatal(1,"result while cancelled");
                    @(negedge clk);
                    flush = 0;
                    rst_n = 1;
                    out_ready = 1;
                    repeat (22) begin
                        @(posedge clk);
                        if (out_valid !== 0) $fatal(1,"cancelled result appeared");
                        @(negedge clk);
                    end
                    cancelled++;
                    i = latency + hold + 1;
                end else begin
                    out_ready = i == latency + hold;
                    @(posedge clk);
                    if (out_valid !== (i >= latency) || (i >= latency && result !== expected))
                        $fatal(1,"op=%0d a=%h b=%h edge %0d valid=%b result=%h expected=%h",
                               kind,x,y,i,out_valid,result,expected);
                    @(negedge clk);
                    if (i == latency + hold) completed++;
                end
            end
        end
    endtask

    logic [31:0] corners [0:7];
    logic [31:0] seed = 32'h0316c0de, x;
    integer i, j, k;
    initial begin
        corners[0] = 0;
        corners[1] = 1;
        corners[2] = 32'hffffffff;
        corners[3] = 32'h80000000;
        corners[4] = 32'h7fffffff;
        corners[5] = 32'hfffffff3;
        corners[6] = 3;
        corners[7] = 32'h00010000;
        @(negedge clk);
        @(negedge clk);
        rst_n = 1;
        for (k=0; k<8; k++)
            for (i=0; i<8; i++)
                for (j=0; j<8; j++) run(k[2:0],corners[i],corners[j],j[1:0],0,0);
        for (i=1; i<=21; i++) begin
            run(3'd4,32'hffff1234,7,2,i,i[0]);
            run(3'd6,32'hffff1234,7,2,i,!i[0]);
            if (i <= 5) run(3'd1,32'hffff1234,7,2,i,i[0]);
            if (i <= 4) run(3'd5,32'hffff1234,0,2,i,i[0]);
        end
        for (i=0; i<4000; i++) begin
            seed = random_word(seed);
            x = random_word(seed ^ 32'h5a5a1234);
            run(seed[2:0],x,random_word(x) >> seed[7:3],seed[9:8],0,0);
        end
        $display("PASS: pipeline_mdu %0d completed %0d cancelled",completed,cancelled);
        $finish;
    end
endmodule
