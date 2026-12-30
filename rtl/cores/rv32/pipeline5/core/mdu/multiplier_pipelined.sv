`timescale 1ns/1ps

// Three elastic stages: operands, partial products, result.
// Accepts one multiplication per cycle while the output drains.
module multiplier_pipelined (
    input  logic clk, rst_n, flush,
    input  logic in_valid,
    output logic in_ready,
    input  logic [1:0] op,      // low bits of the RV32M multiply funct3
    input  logic [31:0] a, b,
    output logic out_valid,
    input  logic out_ready,
    output logic [31:0] result
);
    import mdu_op_pkg::*;

    logic [2:0] valid;
    wire active = rst_n && !flush;
    // A stage moves when it is empty or its successor moves.
    wire move3 = !valid[2] || out_ready;
    wire move2 = !valid[1] || move3;
    wire move1 = !valid[0] || move2;
    assign in_ready = active && move1;
    assign out_valid = active && valid[2];

    always_ff @(posedge clk) begin
        if (!active)
            valid <= 3'b000;
        else begin
            if (move1) valid[0] <= in_valid;
            if (move2) valid[1] <= valid[0];
            if (move3) valid[2] <= valid[1];
        end
    end

    // Stage 1. Bit 32 is the sign for signed operands and zero otherwise,
    // so one signed datapath serves all four operations.
    wire [2:0] funct3 = {1'b0,op};
    logic signed [32:0] a_q, b_q;
    logic high1, high2;
    always_ff @(posedge clk) begin
        if (move1) begin
            a_q <= {a[31] && (funct3 == MDU_MULH || funct3 == MDU_MULHSU), a};
            b_q <= {b[31] && funct3 == MDU_MULH, b};
            high1 <= funct3 != MDU_MUL;
        end
    end

    // Stage 2. The low halves are zero-extended, the high halves are signed.
    wire signed [16:0] a_lo = {1'b0, a_q[15:0]};
    wire signed [16:0] b_lo = {1'b0, b_q[15:0]};
    wire signed [16:0] a_hi = a_q[32:16];
    wire signed [16:0] b_hi = b_q[32:16];
    logic signed [33:0] ll, hl, lh, hh;
    always_ff @(posedge clk) begin
        if (move2) begin
            ll <= a_lo * b_lo;
            hl <= a_hi * b_lo;
            lh <= a_lo * b_hi;
            hh <= a_hi * b_hi;
            high2 <= high1;
        end
    end

    // Stage 3. ll is never negative, so it concatenates with hh modulo 2^64.
    wire signed [34:0] middle = {hl[33],hl} + {lh[33],lh};
    wire [47:0] upper = {hh[31:0],ll[31:16]} + {{13{middle[34]}},middle};
    always_ff @(posedge clk) begin
        if (move3)
            result <= high2 ? upper[47:16] : {upper[15:0],ll[15:0]};
    end
endmodule
