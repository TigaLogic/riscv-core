`timescale 1ns/1ps

module branch_unit_tb;
    logic [31:0] rs1_data, rs2_data;
    logic [2:0] funct3;
    logic branch_en;
    wire branch_taken;
    logic [31:0] operands [0:7];
    integer checks = 0;

    branch_unit dut (.*);

    task automatic check(
        input string label_text,
        input logic [31:0] a, b,
        input logic [2:0] operation,
        input logic enable,
        input logic expected
    );
        rs1_data = a;
        rs2_data = b;
        funct3 = operation;
        branch_en = enable;
        #1;
        checks = checks + 1;
        if (branch_taken !== expected)
            $fatal(1, "FAIL %0d %s: a=%h b=%h f3=%b en=%b expected=%b actual=%b",
                   checks, label_text, a, b, operation, enable, expected, branch_taken);
        $display("PASS %04d: %s a=%h b=%h f3=%b en=%b taken=%b",
                 checks, label_text, a, b, operation, enable, branch_taken);
        #1;
    endtask

    // Flipping the sign bit maps two's-complement order to unsigned order.
    function automatic logic reference_taken(
        input logic [31:0] a, b,
        input integer operation,
        input logic enable
    );
        logic signed_less, unsigned_less, equal;
        equal = (a == b);
        signed_less = ((a ^ 32'h8000_0000) < (b ^ 32'h8000_0000));
        unsigned_less = (a < b);
        case (operation)
            0: reference_taken = equal;
            1: reference_taken = !equal;
            4: reference_taken = signed_less;
            5: reference_taken = !signed_less;
            6: reference_taken = unsigned_less;
            7: reference_taken = !unsigned_less;
            default: reference_taken = 1'b0;
        endcase
        reference_taken = reference_taken && enable;
    endfunction

    initial begin
        if ($test$plusargs("dump")) begin
            $dumpfile("branch_unit_tb.vcd");
            $dumpvars(0, branch_unit_tb);
        end

        check("BEQ equal", 32'hffff_ffff, 32'hffff_ffff, 0, 1, 1);
        check("BEQ different", 0, 1, 0, 1, 0);
        check("BNE different", 0, 1, 1, 1, 1);
        check("BNE equal", 0, 0, 1, 1, 0);
        check("BLT signed minimum", 32'h8000_0000, 32'h7fff_ffff, 4, 1, 1);
        check("BLTU same operands", 32'h8000_0000, 32'h7fff_ffff, 6, 1, 0);
        check("BGE signed minimum", 32'h8000_0000, 32'h7fff_ffff, 5, 1, 0);
        check("BGEU same operands", 32'h8000_0000, 32'h7fff_ffff, 7, 1, 1);
        check("BLT negative equal", 32'hffff_ffff, 32'hffff_ffff, 4, 1, 0);
        check("BGE negative equal", 32'hffff_ffff, 32'hffff_ffff, 5, 1, 1);
        check("BLTU max equal", 32'hffff_ffff, 32'hffff_ffff, 6, 1, 0);
        check("BGEU max equal", 32'hffff_ffff, 32'hffff_ffff, 7, 1, 1);

        operands[0] = 32'h0000_0000;
        operands[1] = 32'h0000_0001;
        operands[2] = 32'h0000_0002;
        operands[3] = 32'h7fff_ffff;
        operands[4] = 32'h8000_0000;
        operands[5] = 32'h8000_0001;
        operands[6] = 32'hffff_fffe;
        operands[7] = 32'hffff_ffff;

        for (integer en = 0; en < 2; en = en + 1)
            for (integer op = 0; op < 8; op = op + 1)
                for (integer i = 0; i < 8; i = i + 1)
                    for (integer j = 0; j < 8; j = j + 1)
                        check("boundary matrix", operands[i], operands[j], op[2:0], en[0],
                              reference_taken(operands[i], operands[j], op, en[0]));

        check("unknown funct3", 0, 0, 3'bx00, 1, 0);
        check("high impedance funct3", 0, 0, 3'b0z0, 1, 0);
        check("disabled unknown operands", 'x, 'x, 3'b000, 0, 0);
        check("recovery", 1, 1, 3'b000, 1, 1);

        $display("PASS: all %0d branch unit checks passed.", checks);
        $finish;
    end
endmodule
