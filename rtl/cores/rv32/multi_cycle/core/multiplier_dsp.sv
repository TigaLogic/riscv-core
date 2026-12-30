`timescale 1ns/1ps

module multiplier_dsp (
    input  logic clk, rst_n, start,
    input  logic [2:0] op,
    input  logic [31:0] a, b,
    output logic busy, done,
    output logic [31:0] result
);
    import mdu_op_pkg::*;

    logic signed [32:0] a_q, b_q;
    logic high_q;
    logic [3:0] valid;
    wire accept = start && !busy && !op[2];
    assign busy = |valid;

    // E0. The extra bit lets the upper limb represent either sign mode.
    always_ff @(posedge clk) begin
        if (rst_n && accept) begin
            a_q <= {a[31] && (op == MDU_MULH || op == MDU_MULHSU), a};
            b_q <= {b[31] && op == MDU_MULH, b};
            high_q <= op != MDU_MUL;
        end
    end

    wire signed [16:0] a_lo = {1'b0, a_q[15:0]};
    wire signed [16:0] b_lo = {1'b0, b_q[15:0]};
    wire signed [16:0] a_hi = a_q[32:16];
    wire signed [16:0] b_hi = b_q[32:16];
    logic signed [33:0] ll, hl, lh, hh;
    logic signed [65:0] sum_lo, sum_hi, product;

    function automatic logic signed [65:0] extend(input logic signed [33:0] value);
        extend = {{32{value[33]}}, value};
    endfunction

    // Only the valid token needs reset. Stale products cannot reach result.
    always_ff @(posedge clk) begin
        // E1
        ll <= a_lo * b_lo;
        hl <= a_hi * b_lo;
        lh <= a_lo * b_hi;
        hh <= a_hi * b_hi;
        // E2
        sum_lo <= extend(ll) + (extend(hl) <<< 16);
        sum_hi <= (extend(lh) <<< 16) + (extend(hh) <<< 32);
        // E3
        product <= sum_lo + sum_hi;
    end

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            valid <= '0;
            done <= 0;
            result <= 0;
        end else begin
            valid <= {valid[2:0], accept};
            done <= valid[3];
            if (valid[3]) // E4
                result <= high_q ? product[63:32] : product[31:0];
        end
    end
endmodule
