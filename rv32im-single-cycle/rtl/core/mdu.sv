`timescale 1ns/1ps

// Independent combinational RV32M multiply/divide unit.
module mdu (
    input  logic [31:0] a,
    input  logic [31:0] b,
    input  logic [2:0]  mdu_op,
    output logic [31:0] mdu_result
);
    import mdu_op_pkg::*;

    logic signed [32:0] mul_a, mul_b;
    logic signed [65:0] product;
    logic signed_divide, a_negative, b_negative;
    logic [31:0] dividend_mag, divisor_mag;
    logic [31:0] quotient_mag, remainder_mag;
    logic [31:0] quotient, remainder;
    logic [31:0] partial_remainder [0:32];

    // One signed multiplier serves all four multiply operations. The
    // added bit explicitly selects signed or unsigned interpretation;
    // the low 32 product bits are identical for every interpretation.
    assign mul_a = {((mdu_op == MDU_MULH || mdu_op == MDU_MULHSU) && a[31]), a};
    assign mul_b = {((mdu_op == MDU_MULH) && b[31]), b};
    assign product = mul_a * mul_b;

    // Convert signed operands to unsigned magnitudes. 0x80000000 is
    // representable as an unsigned 32-bit magnitude.
    assign signed_divide = (mdu_op == MDU_DIV || mdu_op == MDU_REM);
    assign a_negative = signed_divide && a[31];
    assign b_negative = signed_divide && b[31];
    assign dividend_mag = a_negative ? -a : a;
    assign divisor_mag  = b_negative ? -b : b;

    // One fully combinational restoring divider generates both quotient
    // and remainder. Each stage consumes one dividend bit and emits one
    // quotient bit. The remainder can occupy at most the number of bits
    // consumed so far, so only that prefix width needs a subtractor.
    // A divisor containing any higher set bit cannot fit at that stage.
    assign partial_remainder[0] = 32'b0;
    for (genvar stage = 0; stage < 32; stage = stage + 1) begin : divide_stage
        localparam integer WIDTH = stage + 1;
        logic [WIDTH-1:0] shifted_remainder;
        logic [WIDTH:0] difference;
        logic divisor_fits;

        assign shifted_remainder = {partial_remainder[stage], dividend_mag[31-stage]};
        assign difference = {1'b0, shifted_remainder} - {1'b0, divisor_mag[WIDTH-1:0]};
        if (WIDTH < 32) begin : check_upper_bits
            assign divisor_fits = !(|divisor_mag[31:WIDTH]);
        end else begin : full_width
            assign divisor_fits = 1'b1;
        end
        assign quotient_mag[31-stage] = divisor_fits && !difference[WIDTH];
        assign partial_remainder[stage+1] =
            quotient_mag[31-stage] ? difference[WIDTH-1:0] : shifted_remainder;
    end
    assign remainder_mag = partial_remainder[32];

    // Signed division truncates toward zero. A signed nonzero remainder
    // has the sign of the original dividend.
    assign quotient = (a_negative ^ b_negative) ? -quotient_mag : quotient_mag;
    assign remainder = a_negative ? -remainder_mag : remainder_mag;

    always @* begin
        case (mdu_op)
            MDU_MUL:    mdu_result = product[31:0];
            MDU_MULH,
            MDU_MULHSU,
            MDU_MULHU:  mdu_result = product[63:32];
            MDU_DIV,
            MDU_DIVU: begin
                if (b == 0)
                    mdu_result = 32'hffff_ffff;
                else if (signed_divide && a == 32'h8000_0000 && b == 32'hffff_ffff)
                    mdu_result = 32'h8000_0000;
                else
                    mdu_result = quotient;
            end
            MDU_REM,
            MDU_REMU: begin
                if (b == 0)
                    mdu_result = a;
                else if (signed_divide && a == 32'h8000_0000 && b == 32'hffff_ffff)
                    mdu_result = 32'b0;
                else
                    mdu_result = remainder;
            end
            default: mdu_result = 32'b0;
        endcase
    end
endmodule
