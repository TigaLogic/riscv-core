`timescale 1ns/1ps

module divider_iterative (
    input  logic clk, rst_n, start,
    input  logic [2:0] op,
    input  logic [31:0] a, b,
    output logic busy, done,
    output logic [31:0] result
);
    import mdu_op_pkg::*;

    logic [31:0] quotient, divisor;
    logic [32:0] remainder;
    logic [5:0] iterations;
    logic select_rem, negate;

    wire signed_op = op == MDU_DIV || op == MDU_REM;
    wire want_rem = op == MDU_REM || op == MDU_REMU;
    wire overflow = signed_op && a == 32'h80000000 && b == 32'hffffffff;
    wire [32:0] shifted = {remainder[31:0], quotient[31]};
    wire subtract = shifted >= {1'b0, divisor};
    wire [31:0] magnitude = select_rem ? remainder[31:0] : quotient;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            busy <= 0;
            done <= 0;
            result <= 0;
            iterations <= 0;
        end else begin
            done <= 0;
            if (!busy) begin
                if (start && op[2]) begin
                    // E0: exceptional operands complete without entering the loop.
                    if (b == 0) begin
                        result <= want_rem ? a : 32'hffffffff;
                        done <= 1;
                    end else if (overflow) begin
                        result <= want_rem ? 32'b0 : a;
                        done <= 1;
                    end else begin
                        busy <= 1;
                        quotient <= signed_op && a[31] ? -a : a;
                        divisor <= signed_op && b[31] ? -b : b;
                        remainder <= 0;
                        iterations <= 0;
                        select_rem <= want_rem;
                        negate <= signed_op && (want_rem ? a[31] : (a[31] ^ b[31]));
                    end
                end
            end else if (iterations < 32) begin
                // E1..E32: shift one dividend bit in and append one quotient bit.
                remainder <= subtract ? shifted - {1'b0, divisor} : shifted;
                quotient <= {quotient[30:0], subtract};
                iterations <= iterations + 1'b1;
            end else begin
                // E33 uses the registered values from the last iteration.
                result <= negate ? -magnitude : magnitude;
                busy <= 0;
                done <= 1;
            end
        end
    end
endmodule
