`timescale 1ns/1ps

module multiplier_pipelined_tb;
    logic clk = 0, rst_n = 0, flush = 0, in_valid = 0, out_ready = 0;
    logic [1:0] op = 0;
    logic [31:0] a = 0, b = 0;
    wire in_ready, out_valid;
    wire [31:0] result;
    multiplier_pipelined dut (.*);
    always #5 clk = ~clk;

    // One full-width 64-bit product, independent of the RTL split.
    function automatic logic [31:0] reference(input logic [1:0] kind, input logic [31:0] x, y);
        logic signed [63:0] lhs, rhs, full;
        begin
            lhs = $signed({32'b0,x});
            rhs = $signed({32'b0,y});
            if (kind == 2'd1 || kind == 2'd2) lhs = $signed(x);
            if (kind == 2'd1) rhs = $signed(y);
            full = lhs * rhs;
            reference = kind == 0 ? full[31:0] : full[63:32];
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

    logic [31:0] corners [0:9];
    logic [31:0] seed = 32'h0314c0de;
    // Accepted operations that have not left yet.
    logic [31:0] expected [0:8191];
    integer accepted_at [0:8191];
    integer head = 0, tail = 0, cycle = 0;
    integer accepted = 0, returned = 0, cancelled = 0, blocked = 0, full_cycles = 0;
    integer cancel_depth [0:3];

    // Drive, sample before the edge, then update the scoreboard.
    task automatic step(input logic valid, input logic [1:0] kind, input logic [31:0] x, y,
                        input logic ready, kill, reset, output logic took);
        integer count;
        logic want_valid;
        begin
            in_valid = valid;
            op = kind;
            a = x;
            b = y;
            out_ready = ready;
            flush = kill;
            rst_n = !reset;
            @(posedge clk);
            count = tail - head;
            took = 0;
            if (kill || reset) begin
                if ({in_ready,out_valid} !== 2'b00) $fatal(1,"handshake while cancelled");
                cancel_depth[count]++;
                cancelled += count;
                head = tail;
            end else begin
                // Three slots, bubbles collapse, and a full pipe refills as it drains.
                if (in_ready !== (count < 3 || ready))
                    $fatal(1,"cycle %0d in_ready=%b count=%0d ready=%b",cycle,in_ready,count,ready);
                // A result appears exactly three edges after acceptance unless blocked.
                want_valid = count > 0 && cycle >= accepted_at[head] + 3;
                if (out_valid !== want_valid)
                    $fatal(1,"cycle %0d out_valid=%b expected=%b",cycle,out_valid,want_valid);
                if (want_valid && result !== expected[head])
                    $fatal(1,"cycle %0d result=%h expected=%h",cycle,result,expected[head]);
                if (want_valid && !ready) blocked++;
                if (count == 3) full_cycles++;
                if (want_valid && ready) begin
                    head++;
                    returned++;
                end
                if (valid && in_ready) begin
                    expected[tail] = reference(kind,x,y);
                    accepted_at[tail] = cycle;
                    tail++;
                    accepted++;
                    took = 1;
                end
            end
            cycle++;
            @(negedge clk);
        end
    endtask

    integer i, j, k, start_cycle, start_count;
    logic took, held;
    logic [1:0] kind;
    logic [31:0] x, y;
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
        for (i=0; i<4; i++) cancel_depth[i] = 0;
        @(negedge clk);
        step(1,0,1,1,1,0,1,took);

        // Back to back: one acceptance and, after three edges, one result per cycle.
        start_cycle = cycle;
        start_count = returned;
        for (k=0; k<4; k++)
            for (i=0; i<10; i++)
                for (j=0; j<10; j++) begin
                    step(1,k[1:0],corners[i],corners[j],1,0,0,took);
                    if (!took) $fatal(1,"initiation interval above one");
                end
        repeat (3) step(0,0,0,0,1,0,0,took);
        if (returned - start_count != 400 || cycle - start_cycle != 403)
            $fatal(1,"throughput %0d in %0d cycles",returned-start_count,cycle-start_cycle);

        // A blocked output stores exactly three operations and holds the first.
        for (i=0; i<8; i++) begin
            step(1,2'd3,32'hf0000000+i,32'h30000001,0,0,0,took);
            if (took !== (i < 3)) $fatal(1,"capacity");
        end
        repeat (4) step(0,0,0,0,1,0,0,took);
        if (head != tail) $fatal(1,"drain");

        // Random traffic. A refused request is held, then its inputs change.
        held = 0;
        for (i=0; i<8000; i++) begin
            if (!held) begin
                seed = random_word(seed);
                x = seed;
                seed = random_word(seed);
                y = seed;
                seed = random_word(seed);
                kind = seed[1:0];
                if (seed[5:3] == 0) x = corners[seed[9:6] % 10];
                if (seed[12:10] == 0) y = corners[seed[16:13] % 10];
            end else seed = random_word(seed);
            // Long blocked and idle stretches alternate with mixed traffic.
            step(held || seed[20:18] > (i[9] ? 5 : 1), kind, x, y,
                 i[8] ? seed[22:21] == 0 : seed[22:21] != 0,
                 seed[29:24] == 0, seed[29:24] == 1, took);
            held = in_valid && !took && !flush && rst_n;
        end
        flush = 0;
        rst_n = 1;
        repeat (4) step(0,0,0,0,1,0,0,took);
        if (head != tail || accepted != returned + cancelled) $fatal(1,"lost operation");
        for (i=0; i<4; i++)
            if (cancel_depth[i] == 0) $fatal(1,"no cancellation with %0d in flight",i);
        if (blocked < 500 || full_cycles < 500) $fatal(1,"backpressure coverage");
        $display("PASS: multiplier_pipelined II=1 latency=3 accepted %0d returned %0d cancelled %0d blocked %0d",
                 accepted,returned,cancelled,blocked);
        $finish;
    end
endmodule
