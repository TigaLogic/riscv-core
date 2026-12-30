`timescale 1ns/1ps

// Restoring divider, STEPS quotient bits per cycle. One operation at a time.
// The result is held until taken, and a replacement may enter on that edge.
module divider_restoring #(
    parameter integer STEPS = 1     // 1, 2 or 4
) (
    input  logic clk, rst_n, flush,
    input  logic in_valid,
    output logic in_ready,
    input  logic [1:0] op,          // low bits of the RV32M divide funct3
    input  logic [31:0] a, b,
    output logic out_valid,
    input  logic out_ready,
    output logic [31:0] result
);
    import mdu_op_pkg::*;
`ifndef SYNTHESIS
    initial begin
        if (STEPS != 1 && STEPS != 2 && STEPS != 4)
            $fatal(1,"STEPS must be 1, 2 or 4");
    end
`endif

    typedef enum logic [2:0] {IDLE, PREPARE, ITERATE, FINISH, HOLD} state_t;
    localparam logic [5:0] LAST = 6'(32/STEPS - 1);
    state_t state;
    logic [5:0] count;
    logic signed_op, want_rem, negate;
    // Raw operands after acceptance, magnitudes after PREPARE.
    logic [31:0] quotient, divisor, remainder;

    wire active = rst_n && !flush;
    assign in_ready = active && (state == IDLE || (state == HOLD && out_ready));
    assign out_valid = active && state == HOLD;
    wire accept = in_valid && in_ready;
    wire [2:0] funct3 = {1'b1,op};

    // Each step shifts in one dividend bit and subtracts when it fits.
    // The remainder stays below the divisor, so 32 bits hold it.
    wire [31:0] rem_step [0:STEPS];
    wire [31:0] quo_step [0:STEPS];
    assign rem_step[0] = remainder;
    assign quo_step[0] = quotient;
    for (genvar i = 0; i < STEPS; i++) begin : step
        wire [32:0] shifted = {rem_step[i], quo_step[i][31]};
        wire [33:0] difference = {1'b0,shifted} - {2'b00,divisor};
        wire fits = !difference[33];
        assign rem_step[i+1] = fits ? difference[31:0] : shifted[31:0];
        assign quo_step[i+1] = {quo_step[i][30:0], fits};
    end

    wire [31:0] magnitude = want_rem ? remainder : quotient;

    always_ff @(posedge clk) begin
        if (!active)
            state <= IDLE;
        else begin
            case (state)
                IDLE, HOLD: begin
                    if (accept) state <= PREPARE;
                    else if (out_ready) state <= IDLE;
                end
                PREPARE: state <= divisor == 0 ? HOLD : ITERATE;
                ITERATE: if (count == LAST) state <= FINISH;
                FINISH: state <= HOLD;
                default: state <= IDLE;
            endcase
        end
    end

    // Data needs no reset. It is meaningful only in the matching state.
    always_ff @(posedge clk) begin
        case (state)
            IDLE, HOLD: begin
                if (accept) begin
                    quotient <= a;
                    divisor <= b;
                    signed_op <= funct3 == MDU_DIV || funct3 == MDU_REM;
                    want_rem <= funct3 == MDU_REM || funct3 == MDU_REMU;
                end
            end
            PREPARE: begin
                // Division by zero: quotient all ones, remainder is the dividend.
                // INT_MIN / -1 needs no special case: magnitudes 2^31 and 1 give
                // quotient 2^31 without negation, and remainder zero.
                if (divisor == 0)
                    result <= want_rem ? quotient : 32'hffffffff;
                quotient <= signed_op && quotient[31] ? -quotient : quotient;
                divisor <= signed_op && divisor[31] ? -divisor : divisor;
                negate <= signed_op && (quotient[31] ^ (!want_rem && divisor[31]));
                remainder <= 0;
                count <= 0;
            end
            ITERATE: begin
                remainder <= rem_step[STEPS];
                quotient <= quo_step[STEPS];
                count <= count + 1'b1;
            end
            FINISH: result <= negate ? -magnitude : magnitude;
            default: ;
        endcase
    end
endmodule
