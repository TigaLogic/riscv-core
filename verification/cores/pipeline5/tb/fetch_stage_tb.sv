`timescale 1ns/1ps

module fetch_stage_tb;
    logic clk = 0;
    logic rst_n, redirect_valid, req_ready, rsp_valid, rsp_error, out_ready;
    logic [31:0] redirect_pc, rsp_instr;
    wire req_valid, rsp_ready, out_valid, out_error;
    wire [31:0] req_pc, out_pc, out_instr;
    fetch_stage dut (.*);
    always #5 clk = ~clk;

    function automatic [31:0] word(input logic [31:0] addr);
        word = addr ^ 32'hba5e_1234;
    endfunction

    wire [31:0] rom_data;
    wire issue = req_valid && req_ready;
    synchronous_instruction_memory #(.AW(8)) rom (
        .clk(clk), .en(issue), .word_addr(req_pc[9:2]), .rdata(rom_data)
    );

    // The bus queue survives redirects. The architectural queue does not.
    logic [31:0] bus [0:4095], expected [0:4095];
    logic [31:0] next_pc, blocked_pc;
    logic [31:0] random_bits = 32'h325ab731;
    logic blocked, obsolete;
    logic stalled = 0;
    logic [64:0] saved_output;
    always @(posedge clk) begin
        if (rst_n && !redirect_valid && stalled)
            assert ({out_valid,out_pc,out_instr,out_error} === {1'b1,saved_output})
                else $fatal(1, "output changed under backpressure");
        stalled <= out_valid && !out_ready;
        saved_output <= {out_pc,out_instr,out_error};
    end
    integer first, last, front, back, n, delivered, faults, dropped;
    initial begin
        for (n = 0; n < 256; n++)
            rom.mem[n] = word(n*4);
        rst_n = 0;
        redirect_valid = 0;
        req_ready = 0;
        rsp_valid = 0;
        out_ready = 0;
        delivered = 0;
        faults = 0;
        dropped = 0;
        blocked = 0;
        for (n = 0; n < 2048; n++) begin
            @(negedge clk);
            random_bits = {random_bits[30:0], random_bits[31] ^ random_bits[21] ^
                           random_bits[1] ^ random_bits[0]};
            rst_n = n != 0 && n != 64 && n != 1000;
            redirect_valid = n == 35 || n == 36 || n == 42 ||
                             (n > 70 && random_bits[9:6] == 0);
            redirect_pc = n == 35 ? 32'h100 : {random_bits[29:0], 2'b00};
            req_ready = n < 34 || n > 36 && (n < 70 || random_bits[0]);
            out_ready = n < 32 || n > 41 && (n < 70 || random_bits[1]);
            if (!rst_n) begin
                first = 0;
                last = 0;
                front = 0;
                back = 0;
                next_pc = 0;
                blocked = 0;
                obsolete = 0;
            end
            rsp_valid = first < last && (n < 34 || n > 39 && (n < 70 || random_bits[2]));
            rsp_instr = n < 34 ? rom_data : word(bus[first]);
            rsp_error = bus[first][31] && bus[first][5];
            #1;
            if (!rst_n && {req_valid, out_valid, rsp_ready} !== 0)
                $fatal(1, "reset at %d", n);
            if (blocked && {req_valid, req_pc} !== {1'b1, blocked_pc})
                $fatal(1, "unstable request at %d", n);
            if (redirect_valid) begin
                if (out_valid !== 0) $fatal(1, "flush at %d", n);
                front = back;
                next_pc = redirect_pc;
                obsolete = blocked;
            end
            if (n >= 3 && n <= 31 && (!out_valid || !issue))
                $fatal(1, "throughput at %d", n);
            if (out_valid) begin
                if (front == back || {out_pc,out_instr,out_error} !==
                    {expected[front],word(expected[front]),expected[front][31] && expected[front][5]})
                    $fatal(1, "wrong output at %d PC %h expected %h", n,out_pc,expected[front]);
                if (out_ready) begin
                    front++;
                    delivered++;
                    if (out_error) faults++;
                end
            end
            if (rsp_valid && rsp_ready)
                first++;
            if (issue) begin
                bus[last] = req_pc;
                last++;
                if (obsolete) begin
                    dropped++;
                    obsolete = 0;
                end else begin
                    if (req_pc !== next_pc) $fatal(1, "request PC at %d", n);
                    expected[back] = next_pc;
                    back++;
                    next_pc = next_pc + 4;
                end
            end
            blocked = req_valid && !req_ready;
            blocked_pc = req_pc;
            if (last-first > 2 || back-front > 2)
                $fatal(1, "capacity at %d", n);
        end
        if (delivered < 400 || !faults || !dropped)
            $fatal(1, "coverage %d %d %d", delivered, faults, dropped);
        $display("PASS: fetch_stage 2048 cycles, %0d outputs, %0d errors, %0d stale requests", delivered, faults, dropped);
        $finish;
    end
endmodule
