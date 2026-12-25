`timescale 1ns/1ps

module multicycle_mdu (
    input logic clk, rst_n, start,
    input logic [2:0] op,
    input logic [31:0] a, b,
    output logic busy, done,
    output logic [31:0] result
);
    logic select_div;
    logic mul_busy, div_busy, mul_done, div_done;
    logic [31:0] mul_result, div_result, held_result;

    assign busy = mul_busy || div_busy;
    wire accept = rst_n && start && !busy;
    wire mul_start = accept && !op[2];
    wire div_start = accept && op[2];

    multiplier_dsp mul (
        .clk(clk), .rst_n(rst_n), .start(mul_start), .op(op), .a(a), .b(b),
        .busy(mul_busy), .done(mul_done), .result(mul_result)
    );
    divider_iterative div_unit (
        .clk(clk), .rst_n(rst_n), .start(div_start), .op(op), .a(a), .b(b),
        .busy(div_busy), .done(div_done), .result(div_result)
    );

    // Forward the selected registered completion without adding a WAIT edge.
    // Save that value before a new selection can expose an older unit result.
    assign done = select_div ? div_done : mul_done;
    assign result = done ? (select_div ? div_result : mul_result) : held_result;
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            select_div <= 0;
            held_result <= 0;
        end else begin
            if (accept) select_div <= op[2];
            if (done) held_result <= result;
        end
    end
endmodule
