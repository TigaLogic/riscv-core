`timescale 1ns/1ps

module divider_restoring_tb;
    parameter integer STEPS = 1;
    // Sampled edges from acceptance until the result is visible.
    localparam integer NORMAL = 3 + 32/STEPS;
    localparam integer ZERO = 2;

    logic clk = 0, rst_n = 0, flush = 0, in_valid = 0, out_ready = 0;
    logic [1:0] op = 0;
    logic [31:0] a = 0, b = 0;
    wire in_ready, out_valid;
    wire [31:0] result;
    divider_restoring #(.STEPS(STEPS)) dut (.*);
    always #5 clk = ~clk;

    // 0 DIV, 1 DIVU, 2 REM, 3 REMU. Wide signed operands also represent +2^31.
    function automatic logic [31:0] reference(input logic [1:0] kind, input logic [31:0] x, y);
        logic signed [63:0] lhs, rhs, value;
        begin
            lhs = kind[0] ? $signed({32'b0,x}) : $signed(x);
            rhs = kind[0] ? $signed({32'b0,y}) : $signed(y);
            if (y == 0) value = kind[1] ? lhs : -1;
            else value = kind[1] ? lhs % rhs : lhs / rhs;
            reference = value[31:0];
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

    // One operation at most is in flight.
    logic busy = 0;
    logic [31:0] expected;
    integer cycle = 0, due = 0, accepted = 0, returned = 0, cancelled = 0;
    integer zeros = 0, overflows = 0, blocked = 0, replaced = 0;

    task automatic step(input logic valid, input logic [1:0] kind, input logic [31:0] x, y,
                        input logic ready, kill, reset, output logic took);
        logic want_valid, want_ready;
        begin
            in_valid = valid;
            op = kind;
            a = x;
            b = y;
            out_ready = ready;
            flush = kill;
            rst_n = !reset;
            @(posedge clk);
            took = 0;
            if (kill || reset) begin
                if ({in_ready,out_valid} !== 2'b00) $fatal(1,"handshake while cancelled");
                cancelled += busy;
                busy = 0;
            end else begin
                want_valid = busy && cycle >= due;
                want_ready = !busy || (want_valid && ready);
                if (out_valid !== want_valid || in_ready !== want_ready)
                    $fatal(1,"STEPS=%0d cycle %0d due %0d valid=%b/%b ready=%b/%b",STEPS,cycle,due,
                           out_valid,want_valid,in_ready,want_ready);
                if (want_valid && result !== expected)
                    $fatal(1,"STEPS=%0d result=%h expected=%h",STEPS,result,expected);
                if (want_valid && !ready) blocked++;
                if (want_valid && ready) begin
                    returned++;
                    busy = 0;
                    if (valid) replaced++;
                end
                if (valid && in_ready) begin
                    took = 1;
                    busy = 1;
                    accepted++;
                    expected = reference(kind,x,y);
                    due = cycle + (y == 0 ? ZERO : NORMAL);
                    zeros += y == 0;
                    overflows += !kind[0] && x == 32'h80000000 && y == 32'hffffffff;
                end
            end
            cycle++;
            @(negedge clk);
        end
    endtask

    // Accept, then keep offering different operands until the result leaves.
    task automatic divide(input logic [1:0] kind, input logic [31:0] x, y);
        logic took;
        begin
            took = 0;
            while (!took) step(1,kind,x,y,1,0,0,took);
            while (busy && cycle < due) step(1,~kind,~x,y ^ 32'h55,1,0,0,took);
        end
    endtask

    logic [31:0] corners [0:13];
    logic [31:0] seed = 32'h0315c0de, x, y;
    logic [1:0] kind;
    logic took, held;
    integer i, j, k, m, depth;
    initial begin
        corners[0] = 0;
        corners[1] = 1;
        corners[2] = 32'hffffffff;
        corners[3] = 32'h80000000;
        corners[4] = 32'h80000001;
        corners[5] = 32'h7fffffff;
        corners[6] = 2;
        corners[7] = 32'hfffffffe;
        corners[8] = 3;
        corners[9] = 32'hfffffffd;
        corners[10] = 32'h0000ffff;
        corners[11] = 32'h00010000;
        corners[12] = 32'haaaaaaaa;
        corners[13] = 32'h55555555;
        @(negedge clk);
        step(1,0,1,1,1,0,1,took);

        // The architectural special cases, against literal values.
        for (k=0; k<4; k++) begin
            divide(k[1:0],32'h80000000,0);
            if (expected !== (k[1] ? 32'h80000000 : 32'hffffffff)) $fatal(1,"zero reference");
            divide(k[1:0],32'h80000000,32'hffffffff);
            case (k)
                0: if (expected !== 32'h80000000) $fatal(1,"overflow quotient reference");
                2: if (expected !== 0) $fatal(1,"overflow remainder reference");
                1: if (expected !== 0) $fatal(1,"unsigned quotient reference");
                3: if (expected !== 32'h80000000) $fatal(1,"unsigned remainder reference");
            endcase
        end
        for (k=0; k<4; k++)
            for (i=0; i<14; i++)
                for (j=0; j<14; j++) divide(k[1:0],corners[i],corners[j]);

        // Cancel at every depth, by flush and by reset, then reuse at once.
        for (m=0; m<2; m++)
            for (k=0; k<2; k++) begin
                y = k ? 0 : 32'd7;
                for (depth=0; depth<(k ? ZERO : NORMAL)+2; depth++) begin
                    while (busy) step(0,0,0,0,1,0,0,took);
                    step(1,2'd1,32'hfedcba98,y,0,0,0,took);
                    repeat (depth) step(0,0,0,0,0,0,0,took);
                    if (!busy) $fatal(1,"nothing to cancel");
                    step(1,2'd1,1,1,1,m == 0,m == 1,took);
                    divide(2'd2,32'hffffff9c,32'd7);
                end
            end

        // Shifted operands give quotients of every size.
        held = 0;
        for (i=0; i<60000; i++) begin
            seed = random_word(seed);
            if (!held) begin
                x = random_word(seed ^ 32'h1234567);
                y = random_word(x) >> seed[4:0];
                x = x >> (seed[7:5] == 0 ? seed[12:8] : 0);
                if (seed[15:13] == 0) y = -y;
                if (seed[19:16] == 0) y = 0;
                if (seed[23:20] == 0) x = 32'h80000000;
                if (seed[23:20] == 0 && seed[24]) y = 32'hffffffff;
                kind = seed[26:25];
            end
            step(held || seed[28:27] != 0,kind,x,y,seed[30:29] != 0,
                 i % 211 == 0,i % 509 == 0,took);
            held = in_valid && !took && !flush && rst_n;
        end
        flush = 0;
        rst_n = 1;
        while (busy) step(0,0,0,0,1,0,0,took);
        if (accepted != returned + cancelled) $fatal(1,"lost operation");
        if (zeros < 100 || overflows < 20 || blocked < 100 || replaced < 100)
            $fatal(1,"coverage %0d %0d %0d %0d",zeros,overflows,blocked,replaced);
        $display("PASS: divider_restoring STEPS=%0d latency %0d accepted %0d returned %0d cancelled %0d zero %0d overflow %0d blocked %0d",
                 STEPS,NORMAL,accepted,returned,cancelled,zeros,overflows,blocked);
        $finish;
    end
endmodule
