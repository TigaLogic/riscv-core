`timescale 1ns/1ps

module mdu_tb;
    import mdu_op_pkg::*;

    logic [31:0] a, b;
    logic [2:0] mdu_op;
    wire [31:0] mdu_result;
    integer checks = 0;
    logic [31:0] boundaries [0:15];
    logic [31:0] random_state = 32'h6d2b_79f5;
    logic [31:0] random_a, random_b;

    mdu dut (.*);

    // Use extended arithmetic and the language's quotient/remainder
    // operators as an independent reference for the explicit RTL divider.
    function automatic logic [31:0] reference(
        input logic [31:0] operand_a, operand_b,
        input logic [2:0] operation
    );
        logic signed [63:0] signed_a, signed_b, signed_product, signed_result;
        logic [63:0] unsigned_a, unsigned_b, unsigned_product;
        signed_a = {{32{operand_a[31]}}, operand_a};
        signed_b = {{32{operand_b[31]}}, operand_b};
        unsigned_a = {32'b0, operand_a};
        unsigned_b = {32'b0, operand_b};
        unsigned_product = unsigned_a * unsigned_b;
        case (operation)
            MDU_MUL: reference = unsigned_product[31:0];
            MDU_MULH: begin
                signed_product = signed_a * signed_b;
                reference = signed_product[63:32];
            end
            MDU_MULHSU: begin
                signed_product = signed_a * $signed(unsigned_b);
                reference = signed_product[63:32];
            end
            MDU_MULHU: reference = unsigned_product[63:32];
            MDU_DIV: begin
                if (operand_b == 0)
                    reference = 32'hffff_ffff;
                else begin
                    signed_result = signed_a / signed_b;
                    reference = signed_result[31:0];
                end
            end
            MDU_DIVU: reference = (operand_b == 0) ? 32'hffff_ffff : unsigned_a / unsigned_b;
            MDU_REM: begin
                if (operand_b == 0)
                    reference = operand_a;
                else begin
                    signed_result = signed_a % signed_b;
                    reference = signed_result[31:0];
                end
            end
            MDU_REMU: reference = (operand_b == 0) ? operand_a : unsigned_a % unsigned_b;
            default:  reference = 32'b0;
        endcase
    endfunction

    function automatic logic [31:0] xorshift32(input logic [31:0] value);
        logic [31:0] next_value;
        next_value = value ^ (value << 13);
        next_value = next_value ^ (next_value >> 17);
        return next_value ^ (next_value << 5);
    endfunction

    task automatic check(
        input string description,
        input logic [31:0] operand_a, operand_b,
        input logic [2:0] operation,
        input logic [31:0] expected
    );
        a = operand_a;
        b = operand_b;
        mdu_op = operation;
        #1;
        checks = checks + 1;
        if (reference(a, b, mdu_op) !== expected)
            $fatal(1, "FAIL %0d %s reference mismatch", checks, description);
        if (mdu_result !== expected)
            $fatal(1, "FAIL %0d %s: op=%b a=%h b=%h expected=%h actual=%h",
                   checks, description, mdu_op, a, b, expected, mdu_result);
        $display("PASS %04d: %s op=%b a=%h b=%h result=%h",
                 checks, description, mdu_op, a, b, mdu_result);
        #1;
    endtask

    initial begin
        if ($test$plusargs("dump")) begin
            $dumpfile("mdu_tb.vcd");
            $dumpvars(0, mdu_tb);
        end

        // Explicit architectural results, including mixed signedness.
        check("MUL low negative",       'hffff_ffff, 2, MDU_MUL, 'hffff_fffe);
        check("MUL truncation",         'h8000_0000, 2, MDU_MUL, 0);
        check("MUL zero",               'h1234_5678, 0, MDU_MUL, 0);
        check("MULH two negatives",     'hffff_ffff, 'hffff_ffff, MDU_MULH, 0);
        check("MULH negative product", 'hffff_fffe, 3, MDU_MULH, 'hffff_ffff);
        check("MULH minimum squared",  'h8000_0000, 'h8000_0000, MDU_MULH, 'h4000_0000);
        check("MULH maximum squared",  'h7fff_ffff, 'h7fff_ffff, MDU_MULH, 'h3fff_ffff);
        check("MULHSU negative a",      'hffff_ffff, 'hffff_ffff, MDU_MULHSU, 'hffff_ffff);
        check("MULHSU minimum maximum",'h8000_0000, 'hffff_ffff, MDU_MULHSU, 'h8000_0000);
        check("MULHSU positive maximum",'h7fff_ffff,'hffff_ffff, MDU_MULHSU, 'h7fff_fffe);
        check("MULHU maximum squared", 'hffff_ffff, 'hffff_ffff, MDU_MULHU, 'hffff_fffe);
        check("MULHU carry",            'h8000_0000, 2, MDU_MULHU, 1);
        check("MULHU high bit squared", 'h8000_0000, 'h8000_0000, MDU_MULHU, 'h4000_0000);

        check("DIV positive", 7, 3, MDU_DIV, 2);
        check("DIV negative dividend", -32'd7, 3, MDU_DIV, -32'd2);
        check("DIV negative divisor", 7, -32'd3, MDU_DIV, -32'd2);
        check("DIV two negatives", -32'd7, -32'd3, MDU_DIV, 2);
        check("DIV overflow", 'h8000_0000, 'hffff_ffff, MDU_DIV, 'h8000_0000);
        check("DIV zero divisor", -32'd5, 0, MDU_DIV, 'hffff_ffff);
        check("DIV minimum by one", 'h8000_0000, 1, MDU_DIV, 'h8000_0000);
        check("DIV minimum by minimum", 'h8000_0000, 'h8000_0000, MDU_DIV, 1);
        check("DIVU maximum", 'hffff_ffff, 2, MDU_DIVU, 'h7fff_ffff);
        check("DIVU dividend smaller", 1, 'hffff_ffff, MDU_DIVU, 0);
        check("DIVU zero divisor", 'h8000_0000, 0, MDU_DIVU, 'hffff_ffff);
        check("DIVU equal", 'hffff_ffff, 'hffff_ffff, MDU_DIVU, 1);

        check("REM negative dividend", -32'd7, 3, MDU_REM, -32'd1);
        check("REM negative divisor", 7, -32'd3, MDU_REM, 1);
        check("REM two negatives", -32'd7, -32'd3, MDU_REM, -32'd1);
        check("REM overflow", 'h8000_0000, 'hffff_ffff, MDU_REM, 0);
        check("REM zero divisor", 'h8000_0000, 0, MDU_REM, 'h8000_0000);
        check("REMU maximum", 'hffff_ffff, 2, MDU_REMU, 1);
        check("REMU zero divisor", 'hffff_ffff, 0, MDU_REMU, 'hffff_ffff);
        check("REMU dividend smaller", 1, 'hffff_ffff, MDU_REMU, 1);
        check("REMU equal", 'h8000_0000, 'h8000_0000, MDU_REMU, 0);

        boundaries[0]  = 0;
        boundaries[1]  = 1;
        boundaries[2]  = 2;
        boundaries[3]  = 3;
        boundaries[4]  = 32'h7fff_ffff;
        boundaries[5]  = 32'h8000_0000;
        boundaries[6]  = 32'h8000_0001;
        boundaries[7]  = 32'hffff_fffe;
        boundaries[8]  = 32'hffff_ffff;
        boundaries[9]  = 32'h0000_ffff;
        boundaries[10] = 32'hffff_0000;
        boundaries[11] = 32'h5555_5555;
        boundaries[12] = 32'haaaa_aaaa;
        boundaries[13] = 32'h4000_0000;
        boundaries[14] = 32'h0001_0000;
        boundaries[15] = 32'hdead_beef;

        for (integer i = 0; i < 16; i = i + 1)
            for (integer j = 0; j < 16; j = j + 1)
                for (integer op = 0; op < 8; op = op + 1)
                    check("boundary matrix", boundaries[i], boundaries[j], op[2:0],
                          reference(boundaries[i], boundaries[j], op[2:0]));

        // Each deterministic random pair is exercised in all eight modes.
        // Bias some divisors toward small signed integers and powers of two
        // to exercise quotient bits beyond the common random result 0 or 1.
        for (integer pair = 0; pair < 512; pair = pair + 1) begin
            random_state = xorshift32(random_state);
            random_a = random_state;
            random_state = xorshift32(random_state);
            random_b = random_state;
            case (pair % 4)
                1: random_b = {{20{random_b[11]}}, random_b[11:0]};
                2: random_b = 32'd1 << random_b[4:0];
                3: random_a = {{20{random_a[11]}}, random_a[11:0]};
                default: ;
            endcase
            for (integer op = 0; op < 8; op = op + 1)
                check("deterministic random", random_a, random_b, op[2:0],
                      reference(random_a, random_b, op[2:0]));
        end

        check("unknown operation", 7, 3, 3'bx00, 0);
        check("high impedance operation", 7, 3, 3'b0z1, 0);
        check("recovery", 7, 3, MDU_DIV, 2);

        $display("PASS: all %0d MDU checks passed.", checks);
        $finish;
    end
endmodule
