`timescale 1ns/1ps

// Independent scoreboard for one eight-word window.
module imem_window_check #(parameter logic [31:0] BASE = 0) (
    input logic clk, output logic done
);
    logic rst_n = 0, req_valid = 0, rsp_ready = 0;
    logic [31:0] req_pc = 0;
    wire req_ready, rsp_valid, rsp_error;
    wire [31:0] rsp_instr;
    instruction_memory_adapter #(.IMEM_BASE(BASE), .IMEM_ADDR_WIDTH(3)) dut (.*);

    integer cycle, k, accepted = 0, returned = 0, errors = 0, stalls = 0;
    logic pending, want_error, held;
    logic [31:0] want, seed, pick;
    logic [32:0] last;
    initial begin
        done = 0;
        pending = 0;
        held = 0;
        seed = 32'h51ab39c7 ^ BASE;
        for (k=0; k<8; k++) dut.rom.mem[k] = 32'hc0de0000 + k;
        for (cycle=0; cycle<4000; cycle++) begin
            @(negedge clk);
            seed = {seed[30:0],seed[31]^seed[21]^seed[1]^seed[0]};
            rst_n = cycle > 1 && cycle % 397 != 0;
            // A stalled request must hold its address.
            if (!held || !rst_n) begin
                req_valid = seed[3] || cycle % 200 < 40;
                case (seed[6:4])
                    0: pick = 32;           // first word past the end
                    1: pick = -4;           // last word before the base
                    2: pick = {27'b0,seed[11:7]};  // possibly misaligned
                    3: pick = 28;           // last valid word
                    4: pick = seed & ~32'd3;
                    default: pick = {27'b0,seed[11:9],2'b0};
                endcase
                req_pc = BASE + pick;
            end
            rsp_ready = seed[0] || cycle % 200 < 40;
            @(posedge clk);
            held = req_valid && !req_ready;
            if (!rst_n) begin
                if ({req_ready,rsp_valid,dut.rom.en} !== 0) $fatal(1,"active during reset");
                pending = 0;
            end else begin
                if (rsp_valid !== pending || req_ready !== (!pending || rsp_ready))
                    $fatal(1,"handshake cycle %0d",cycle);
                if (pending && (rsp_error !== want_error || (!want_error && rsp_instr !== want)))
                    $fatal(1,"response cycle %0d",cycle);
                if (pending && !rsp_ready) stalls++;
                if (pending && rsp_ready) begin
                    returned++;
                    pending = 0;
                end
                if (req_valid && req_ready) begin
                    last = {1'b0,BASE} + 33'd32;
                    want_error = |req_pc[1:0] || req_pc < BASE || {1'b0,req_pc} >= last;
                    want = 32'hc0de0000 + ((req_pc - BASE) >> 2);
                    if (dut.rom.en !== !want_error) $fatal(1,"array enable pc=%h",req_pc);
                    pending = 1;
                    accepted++;
                    errors += want_error;
                end else if (dut.rom.en !== 0) $fatal(1,"idle array enable");
            end
        end
        if (errors < 100 || stalls < 100 || accepted - errors < 100) $fatal(1,"coverage");
        $display("window %h: %0d accepted %0d returned %0d errors %0d stalls",
                 BASE,accepted,returned,errors,stalls);
        done = 1;
    end
endmodule

module instruction_memory_adapter_tb;
    logic clk = 0;
    always #5 clk = ~clk;
    wire [2:0] done;
    imem_window_check #(.BASE(32'h0000_0000)) low (.clk(clk), .done(done[0]));
    imem_window_check #(.BASE(32'h0000_0100)) offset (.clk(clk), .done(done[1]));
    imem_window_check #(.BASE(32'hffff_ffe0)) high (.clk(clk), .done(done[2]));
    initial begin
        wait (&done);
        $display("PASS: instruction_memory_adapter 3 windows");
        $finish;
    end
endmodule
