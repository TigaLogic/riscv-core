`timescale 1ns/1ps

// Joins the multiplier and divider. The caller keeps at most one operation
// in flight, so results need no ordering between the two units.
module pipeline_mdu #(
    parameter integer DIV_STEPS = 2
) (
    input  logic clk, rst_n, flush,
    input  logic in_valid,
    output logic in_ready,
    input  logic [2:0] op,      // RV32M funct3
    input  logic [31:0] a, b,
    output logic out_valid,
    input  logic out_ready,
    output logic [31:0] result
);
    logic mul_ready, mul_valid, div_ready, div_valid;
    logic [31:0] mul_result, div_result;

    multiplier_pipelined multiplier (
        .clk(clk), .rst_n(rst_n), .flush(flush),
        .in_valid(in_valid && !op[2]), .in_ready(mul_ready), .op(op[1:0]), .a(a), .b(b),
        .out_valid(mul_valid), .out_ready(out_ready), .result(mul_result)
    );
    divider_restoring #(.STEPS(DIV_STEPS)) divider (
        .clk(clk), .rst_n(rst_n), .flush(flush),
        .in_valid(in_valid && op[2]), .in_ready(div_ready), .op(op[1:0]), .a(a), .b(b),
        .out_valid(div_valid), .out_ready(out_ready), .result(div_result)
    );
    assign in_ready = op[2] ? div_ready : mul_ready;
    assign out_valid = mul_valid || div_valid;
    assign result = div_valid ? div_result : mul_result;
endmodule
