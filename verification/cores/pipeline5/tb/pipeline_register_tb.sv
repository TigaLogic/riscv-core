`timescale 1ns/1ps

module pipeline_register_tb;
    logic clk = 0;
    logic rst_n, flush, in_valid, out_ready;
    logic [63:0] in_data;
    wire in_ready, out_valid;
    wire [63:0] out_data;
    logic full;
    logic [63:0] expected;
    integer step;

    always #5 clk = ~clk;
    pipeline_register dut (.*);

    initial begin
        rst_n = 0;
        flush = 0;
        in_valid = 0;
        out_ready = 0;
        full = 0;
        for (step = 0; step < 1024; step++) begin
            @(negedge clk);
            rst_n = step % 53 != 0;
            flush = step % 17 == 0;
            in_valid = step[0] || step[3];
            out_ready = step[1];
            in_data = {~step, step};
            #1;
            if (!rst_n || flush) begin
                if ({in_ready, out_valid} !== 2'b00)
                    $fatal(1, "Transfer during cancellation at %d", step);
                full = 0;
            end else begin
                if (out_valid !== full || (full && out_data !== expected))
                    $fatal(1, "Output mismatch at %d", step);
                if (full && out_ready)
                    full = 0;
                if (in_ready !== !full)
                    $fatal(1, "Ready mismatch at %d", step);
                if (in_valid && in_ready) begin
                    expected = in_data;
                    full = 1;
                end
            end
            @(posedge clk);
            #1;
            if (out_valid !== full || (full && out_data !== expected))
                $fatal(1, "Capture mismatch at %d", step);
        end
        $display("PASS: pipeline_register 1024 cycles");
        $finish;
    end
endmodule
