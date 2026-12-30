`timescale 1ns/1ps

module alu_tb;
    import alu_op_pkg::*;

    logic [63:0] operand_a = 64'd0;
    logic [63:0] operand_b = 64'd0;
    logic [3:0] alu_op = ALU_ADD;
    logic [31:0] result_32;
    logic [63:0] result_64;
    logic [4:0] result_5;
    logic result_1;
    logic [63:0] random_state = 64'hD1B5_4A32_CAFE_0249;
    integer checks = 0;

    alu dut (
        .a(operand_a[31:0]), .b(operand_b[31:0]),
        .alu_op(alu_op), .alu_result(result_32)
    );

    alu #(.XLEN(64)) dut_64 (
        .a(operand_a), .b(operand_b),
        .alu_op(alu_op), .alu_result(result_64)
    );

    alu #(.XLEN(5)) dut_5 (
        .a(operand_a[4:0]), .b(operand_b[4:0]),
        .alu_op(alu_op), .alu_result(result_5)
    );

    alu #(.XLEN(1)) dut_1 (
        .a(operand_a[0]), .b(operand_b[0]),
        .alu_op(alu_op), .alu_result(result_1)
    );

    // Reference computations use a 64-bit masked value. Signed comparison
    // biases the sign bit; arithmetic right shift explicitly fills the
    // vacated high bits. These avoid relying on the DUT's signed casts.
    function automatic logic [63:0] reference_result(
        input logic [3:0]  operation,
        input logic [63:0] left_operand,
        input logic [63:0] right_operand,
        input integer      width
    );
        logic [63:0] mask, sign_mask, left_value, right_value, result;
        integer unsigned shift_amount;
        mask = 64'hFFFF_FFFF_FFFF_FFFF >> (64 - width);
        sign_mask = 64'd1 << (width - 1);
        left_value = left_operand & mask;
        right_value = right_operand & mask;
        shift_amount = int'(right_value & ((64'd1 << $clog2(width)) - 1));

        case (operation)
            ALU_ADD:  result = left_value + right_value;
            ALU_SUB:  result = left_value - right_value;
            ALU_AND:  result = left_value & right_value;
            ALU_OR:   result = left_value | right_value;
            ALU_XOR:  result = left_value ^ right_value;
            ALU_SLL:  result = left_value << shift_amount;
            ALU_SRL:  result = left_value >> shift_amount;
            ALU_SRA: begin
                result = left_value >> shift_amount;
                if ((left_value & sign_mask) != 0)
                    result = result | (mask ^ (mask >> shift_amount));
            end
            ALU_SLT:  result = {63'b0, ((left_value ^ sign_mask) < (right_value ^ sign_mask))};
            ALU_SLTU: result = {63'b0, (left_value < right_value)};
            default:  result = 64'd0;
        endcase
        return result & mask;
    endfunction

    // Deterministic xorshift64 avoids simulator-dependent random sequences.
    function automatic logic [63:0] next_random(input logic [63:0] state);
        state = state ^ (state << 13);
        state = state ^ (state >> 7);
        return state ^ (state << 17);
    endfunction

    task automatic check_alu(
        input logic [3:0]  operation,
        input logic [63:0] left_operand,
        input logic [63:0] right_operand,
        input logic [31:0] expected_32,
        input string       description
    );
        logic [63:0] expected_64, expected_5, expected_1;
        operand_a = left_operand;
        operand_b = right_operand;
        alu_op = operation;
        expected_64 = reference_result(operation, left_operand, right_operand, 64);
        expected_5 = reference_result(operation, left_operand, right_operand, 5);
        expected_1 = reference_result(operation, left_operand, right_operand, 1);
        #1;
        if (result_32 !== expected_32 ||
            result_64 !== expected_64 ||
            result_5 !== expected_5[4:0] ||
            result_1 !== expected_1[0])
            $fatal(1, "%s op=%b a=%h b=%h expected=%h/%h/%h/%b got=%h/%h/%h/%b",
                   description, alu_op, operand_a, operand_b,
                   expected_32, expected_64, expected_5[4:0], expected_1[0],
                   result_32, result_64, result_5, result_1);
        checks = checks + 1;
        $display("PASS %04d: %s (op=%b a=%h b=%h r32=%h r64=%h r5=%h r1=%b)",
                 checks, description, alu_op, operand_a, operand_b,
                 result_32, result_64, result_5, result_1);
        #1;
    endtask

    task automatic check_reference(
        input logic [3:0]  operation,
        input logic [63:0] left_operand,
        input logic [63:0] right_operand,
        input string       description
    );
        logic [63:0] expected;
        expected = reference_result(operation, left_operand, right_operand, 32);
        check_alu(operation, left_operand, right_operand, expected[31:0], description);
    endtask

    task automatic random_operation(input logic [3:0] operation);
        logic [63:0] left_operand, right_operand;
        for (integer index = 0; index < 128; index = index + 1) begin
            random_state = next_random(random_state);
            left_operand = random_state;
            random_state = next_random(random_state);
            right_operand = random_state;
            check_reference(operation, left_operand, right_operand,
                            $sformatf("random op %h vector %0d", operation, index));
        end
    endtask

    initial begin
        #10000;
        $fatal(1, "ALU testbench timed out");
    end

    initial begin
        if ($test$plusargs("dump")) begin
            $dumpfile("alu_tb.vcd");
            $dumpvars(0, alu_tb);
        end

        if ({ALU_ADD, ALU_SUB, ALU_AND, ALU_OR, ALU_XOR, ALU_SLL,
             ALU_SRL, ALU_SRA, ALU_SLT, ALU_SLTU} !==
            {4'h0, 4'h8, 4'h7, 4'h6, 4'h4, 4'h1, 4'h5, 4'hD, 4'h2, 4'h3})
            $fatal(1, "Unexpected ALU operation encoding");

        // Directed RV32 checks use explicit expected values. Wider and
        // narrower instances receive the corresponding operand slices.
        check_alu(ALU_ADD, 64'd0, 64'd0, 32'h0000_0000, "ADD zero");
        check_alu(ALU_ADD, 64'h1234_5678, 64'h1111_1111, 32'h2345_6789, "ADD mixed");
        check_alu(ALU_ADD, 64'hFFFF_FFFF, 64'd1, 32'h0000_0000, "ADD unsigned carry");
        check_alu(ALU_ADD, 64'h7FFF_FFFF, 64'd1, 32'h8000_0000, "ADD signed positive overflow");
        check_alu(ALU_ADD, 64'h8000_0000, 64'h8000_0000, 32'h0000_0000, "ADD signed negative overflow");
        check_alu(ALU_ADD, 64'h7FFF_FFFF_FFFF_FFFF, 64'd1, 32'h0000_0000, "ADD 64-bit signed boundary");
        check_alu(ALU_ADD, 64'hFFFF_FFFF_FFFF_FFFF, 64'd1, 32'h0000_0000, "ADD 64-bit carry");

        check_alu(ALU_SUB, 64'd0, 64'd1, 32'hFFFF_FFFF, "SUB unsigned borrow");
        check_alu(ALU_SUB, 64'h1234_5678, 64'h1111_1111, 32'h0123_4567, "SUB mixed");
        check_alu(ALU_SUB, 64'h8000_0000, 64'd1, 32'h7FFF_FFFF, "SUB signed negative overflow");
        check_alu(ALU_SUB, 64'h7FFF_FFFF, 64'hFFFF_FFFF, 32'h8000_0000, "SUB signed positive overflow");
        check_alu(ALU_SUB, 64'hFFFF_FFFF, 64'hFFFF_FFFF, 32'h0000_0000, "SUB equal operands");
        check_alu(ALU_SUB, 64'h8000_0000_0000_0000, 64'd1, 32'hFFFF_FFFF, "SUB 64-bit signed boundary");
        check_alu(ALU_SUB, 64'h0000_0001_0000_0000, 64'd1, 32'hFFFF_FFFF, "SUB across 32-bit boundary");

        check_alu(ALU_AND, 64'hAAAA_AAAA, 64'h5555_5555, 32'h0000_0000, "AND alternating bits");
        check_alu(ALU_AND, 64'hFFFF_FFFF, 64'h89AB_CDEF, 32'h89AB_CDEF, "AND all ones");
        check_alu(ALU_AND, 64'd0, 64'hFFFF_FFFF, 32'h0000_0000, "AND zero");
        check_alu(ALU_OR, 64'hAAAA_AAAA, 64'h5555_5555, 32'hFFFF_FFFF, "OR alternating bits");
        check_alu(ALU_OR, 64'd0, 64'h89AB_CDEF, 32'h89AB_CDEF, "OR zero");
        check_alu(ALU_OR, 64'hFFFF_FFFF, 64'h89AB_CDEF, 32'hFFFF_FFFF, "OR all ones");
        check_alu(ALU_XOR, 64'h89AB_CDEF, 64'h89AB_CDEF, 32'h0000_0000, "XOR equal operands");
        check_alu(ALU_XOR, 64'hAAAA_AAAA, 64'h5555_5555, 32'hFFFF_FFFF, "XOR alternating bits");
        check_alu(ALU_XOR, 64'h1234_5678, 64'hFFFF_0000, 32'hEDCB_5678, "XOR mixed");

        check_alu(ALU_SLL, 64'h8000_0001, 64'd0, 32'h8000_0001, "SLL zero shift");
        check_alu(ALU_SLL, 64'd1, 64'd31, 32'h8000_0000, "SLL shift 31");
        check_alu(ALU_SLL, 64'd1, 64'd32, 32'h0000_0001, "SLL RV32 masks bit 5");
        check_alu(ALU_SLL, 64'h8000_0001, 64'd1, 32'h0000_0002, "SLL discards high bit");
        check_alu(ALU_SLL, 64'd1, 64'hFFFF_FFFF_FFFF_FFFF, 32'h8000_0000, "SLL all shift bits set");
        check_alu(ALU_SRL, 64'h8000_0000, 64'd0, 32'h8000_0000, "SRL zero shift");
        check_alu(ALU_SRL, 64'h8000_0000, 64'd31, 32'h0000_0001, "SRL shift 31");
        check_alu(ALU_SRL, 64'h8000_0000, 64'd32, 32'h8000_0000, "SRL RV32 masks bit 5");
        check_alu(ALU_SRL, 64'hFFFF_FFFF, 64'd1, 32'h7FFF_FFFF, "SRL zero fill");
        check_alu(ALU_SRL, 64'h8000_0000_0000_0000, 64'd63, 32'h0000_0000, "SRL 64-bit high bit");
        check_alu(ALU_SRA, 64'h8000_0000, 64'd0, 32'h8000_0000, "SRA zero shift");
        check_alu(ALU_SRA, 64'h8000_0000, 64'd1, 32'hC000_0000, "SRA sign fill");
        check_alu(ALU_SRA, 64'h8000_0000, 64'd31, 32'hFFFF_FFFF, "SRA negative shift 31");
        check_alu(ALU_SRA, 64'h8000_0000, 64'd32, 32'h8000_0000, "SRA RV32 masks bit 5");
        check_alu(ALU_SRA, 64'h7FFF_FFFF, 64'd31, 32'h0000_0000, "SRA positive shift 31");
        check_alu(ALU_SRA, 64'h8000_0000_0000_0001, 64'd63, 32'h0000_0000, "SRA 64-bit negative");

        check_alu(ALU_SLT, 64'd0, 64'd0, 32'h0000_0000, "SLT equal");
        check_alu(ALU_SLT, 64'hFFFF_FFFF, 64'd0, 32'h0000_0001, "SLT negative less than zero");
        check_alu(ALU_SLT, 64'd0, 64'hFFFF_FFFF, 32'h0000_0000, "SLT zero versus negative");
        check_alu(ALU_SLT, 64'h8000_0000, 64'h7FFF_FFFF, 32'h0000_0001, "SLT signed extrema");
        check_alu(ALU_SLT, 64'h7FFF_FFFF, 64'h8000_0000, 32'h0000_0000, "SLT reversed extrema");
        check_alu(ALU_SLT, 64'hFFFF_FFFE, 64'hFFFF_FFFF, 32'h0000_0001, "SLT two negatives");
        check_alu(ALU_SLT, 64'h8000_0000_0000_0000, 64'h7FFF_FFFF_FFFF_FFFF,
                  32'h0000_0000, "SLT 64-bit signed extrema");
        check_alu(ALU_SLTU, 64'hFFFF_FFFF, 64'hFFFF_FFFF, 32'h0000_0000, "SLTU equal");
        check_alu(ALU_SLTU, 64'd0, 64'hFFFF_FFFF, 32'h0000_0001, "SLTU zero versus maximum");
        check_alu(ALU_SLTU, 64'hFFFF_FFFF, 64'd0, 32'h0000_0000, "SLTU maximum versus zero");
        check_alu(ALU_SLTU, 64'h8000_0000, 64'h7FFF_FFFF, 32'h0000_0000, "SLTU unsigned high bit");
        check_alu(ALU_SLTU, 64'h7FFF_FFFF, 64'h8000_0000, 32'h0000_0001, "SLTU reversed extrema");
        check_alu(ALU_SLTU, 64'h0000_0001_0000_0000, 64'h0000_0000_FFFF_FFFF,
                  32'h0000_0001, "SLTU 64-bit upper word");

        // Sweep every RV64 shift amount, also covering both copies of the
        // RV32 mask range and the non-power-of-two five-bit datapath.
        for (integer amount = 0; amount < 64; amount = amount + 1) begin
            check_reference(ALU_SLL, 64'h8000_0000_8000_0015,
                            64'hA5A5_5A5A_FFFF_FFC0 | 64'(amount),
                            $sformatf("SLL shift sweep %0d", amount));
            check_reference(ALU_SRL, 64'h8000_0000_8000_0015,
                            64'hA5A5_5A5A_FFFF_FFC0 | 64'(amount),
                            $sformatf("SRL shift sweep %0d", amount));
            check_reference(ALU_SRA, 64'h8000_0000_8000_0015,
                            64'hA5A5_5A5A_FFFF_FFC0 | 64'(amount),
                            $sformatf("SRA shift sweep %0d", amount));
        end

        random_operation(ALU_ADD);
        random_operation(ALU_SUB);
        random_operation(ALU_AND);
        random_operation(ALU_OR);
        random_operation(ALU_XOR);
        random_operation(ALU_SLL);
        random_operation(ALU_SRL);
        random_operation(ALU_SRA);
        random_operation(ALU_SLT);
        random_operation(ALU_SLTU);

        check_alu(4'h9, 64'hFFFF_FFFF_FFFF_FFFF, 64'd1, 32'h0000_0000, "reserved operation 9");
        check_alu(4'hA, 64'hFFFF_FFFF_FFFF_FFFF, 64'd1, 32'h0000_0000, "reserved operation A");
        check_alu(4'hB, 64'hFFFF_FFFF_FFFF_FFFF, 64'd1, 32'h0000_0000, "reserved operation B");
        check_alu(4'hC, 64'hFFFF_FFFF_FFFF_FFFF, 64'd1, 32'h0000_0000, "reserved operation C");
        check_alu(4'hE, 64'hFFFF_FFFF_FFFF_FFFF, 64'd1, 32'h0000_0000, "reserved operation E");
        check_alu(4'hF, 64'hFFFF_FFFF_FFFF_FFFF, 64'd1, 32'h0000_0000, "reserved operation F");
        check_alu(4'bx001, 64'hFFFF_FFFF_FFFF_FFFF, 64'd1, 32'h0000_0000, "unknown operation bit");
        check_alu(4'b1z01, 64'hFFFF_FFFF_FFFF_FFFF, 64'd1, 32'h0000_0000, "high impedance operation bit");
        check_alu(4'bxxxx, 64'hFFFF_FFFF_FFFF_FFFF, 64'd1, 32'h0000_0000, "all unknown operation");
        check_alu(ALU_ADD, 64'd5, 64'd7, 32'h0000_000C, "valid operation after undefined value");

        if (checks != 1534)
            $fatal(1, "Expected 1534 checks, executed %0d", checks);
        $display("PASS: all %0d ALU checks passed.", checks);
        $finish;
    end
endmodule
