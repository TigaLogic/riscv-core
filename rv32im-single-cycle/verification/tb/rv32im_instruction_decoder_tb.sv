`timescale 1ns/1ps

module rv32im_instruction_decoder_tb;
    import alu_op_pkg::*;
    import imm_sel_pkg::*;
    import decode_ctrl_pkg::*;
    import mdu_op_pkg::*;

    typedef struct packed {
        logic [3:0] alu_op;
        logic [2:0] imm_sel;
        logic [1:0] alu_src_a;
        logic       alu_src_b;
        logic       exec_sel;
        logic [2:0] mdu_op;
        logic [1:0] wb_sel;
        logic [1:0] next_pc_sel;
        logic       branch_en;
        logic       reg_write;
        logic       mem_read;
        logic       mem_write;
        logic       illegal_instr;
        logic       ecall_req;
        logic       ebreak_req;
    } control_t;

    logic [31:0] instr = 32'h0000_0000;
    wire [6:0] opcode, funct7;
    wire [2:0] funct3;
    wire [4:0] rs1, rs2, rd;
    wire [3:0] alu_op;
    wire [2:0] imm_sel, mdu_op;
    wire [1:0] alu_src_a, wb_sel, next_pc_sel;
    wire alu_src_b, exec_sel, branch_en, reg_write, mem_read, mem_write;
    wire illegal_instr, ecall_req, ebreak_req;
    wire control_t actual_control;
    integer checks = 0;

    assign actual_control = {alu_op, imm_sel, alu_src_a, alu_src_b, exec_sel, mdu_op,
                             wb_sel, next_pc_sel, branch_en, reg_write,
                             mem_read, mem_write, illegal_instr, ecall_req, ebreak_req};

    rv32im_instruction_decoder dut (
        .instr(instr), .opcode(opcode), .funct3(funct3), .funct7(funct7),
        .rs1(rs1), .rs2(rs2), .rd(rd), .alu_op(alu_op), .imm_sel(imm_sel),
        .alu_src_a(alu_src_a), .alu_src_b(alu_src_b), .exec_sel(exec_sel), .mdu_op(mdu_op),
        .wb_sel(wb_sel), .next_pc_sel(next_pc_sel), .branch_en(branch_en),
        .reg_write(reg_write), .mem_read(mem_read), .mem_write(mem_write),
        .illegal_instr(illegal_instr), .ecall_req(ecall_req), .ebreak_req(ebreak_req)
    );

    function automatic control_t invalid_control();
        control_t result;
        result = '0;
        result.alu_op = ALU_ADD;
        result.imm_sel = IMM_NONE;
        result.alu_src_a = ALU_SRC_A_RS1;
        result.alu_src_b = ALU_SRC_B_RS2;
        result.exec_sel = EXEC_ALU;
        result.mdu_op = MDU_MUL;
        result.wb_sel = WB_EXEC;
        result.next_pc_sel = NEXT_PC_SEQ;
        result.illegal_instr = 1'b1;
        return result;
    endfunction

    function automatic control_t legal_default();
        control_t result;
        result = invalid_control();
        result.illegal_instr = 1'b0;
        return result;
    endfunction

    function automatic control_t alu_control(
        input logic [3:0] operation,
        input logic       immediate_operand
    );
        control_t result;
        result = legal_default();
        result.alu_op = operation;
        result.reg_write = 1'b1;
        if (immediate_operand) begin
            result.imm_sel = IMM_I;
            result.alu_src_b = ALU_SRC_B_IMM;
        end
        return result;
    endfunction

    function automatic control_t mdu_control(input logic [2:0] operation);
        control_t result;
        result = legal_default();
        result.exec_sel = EXEC_MDU;
        result.mdu_op = operation;
        result.reg_write = 1'b1;
        return result;
    endfunction

    function automatic control_t upper_control(input logic use_pc);
        control_t result;
        result = legal_default();
        result.imm_sel = IMM_U;
        result.alu_src_a = use_pc ? ALU_SRC_A_PC : ALU_SRC_A_ZERO;
        result.alu_src_b = ALU_SRC_B_IMM;
        result.reg_write = 1'b1;
        return result;
    endfunction

    function automatic control_t jump_control(input logic indirect);
        control_t result;
        result = legal_default();
        result.imm_sel = indirect ? IMM_I : IMM_J;
        result.alu_src_b = indirect ? ALU_SRC_B_IMM : ALU_SRC_B_RS2;
        result.wb_sel = WB_PC_PLUS4;
        result.next_pc_sel = indirect ? NEXT_PC_JALR : NEXT_PC_JAL;
        result.reg_write = 1'b1;
        return result;
    endfunction

    function automatic control_t branch_control();
        control_t result;
        result = legal_default();
        result.imm_sel = IMM_B;
        result.next_pc_sel = NEXT_PC_BRANCH;
        result.branch_en = 1'b1;
        return result;
    endfunction

    function automatic control_t load_control();
        control_t result;
        result = alu_control(ALU_ADD, 1'b1);
        result.wb_sel = WB_LOAD;
        result.mem_read = 1'b1;
        return result;
    endfunction

    function automatic control_t store_control();
        control_t result;
        result = legal_default();
        result.imm_sel = IMM_S;
        result.alu_src_b = ALU_SRC_B_IMM;
        result.mem_write = 1'b1;
        return result;
    endfunction

    function automatic control_t stop_control(input logic breakpoint);
        control_t result;
        result = legal_default();
        result.ecall_req = !breakpoint;
        result.ebreak_req = breakpoint;
        return result;
    endfunction

    function automatic logic [31:0] encode_fields(
        input logic [6:0] f7,
        input logic [4:0] source2,
        input logic [4:0] source1,
        input logic [2:0] f3,
        input logic [4:0] destination,
        input logic [6:0] op
    );
        return {f7, source2, source1, f3, destination, op};
    endfunction

    task automatic check_decode(
        input logic [31:0] word,
        input control_t    expected,
        input string       description
    );
        instr = word;
        #1;
        if ({funct7, rs2, rs1, funct3, rd, opcode} !== word)
            $fatal(1, "%s field extraction failed: instr=%h got=%h",
                   description, word, {funct7, rs2, rs1, funct3, rd, opcode});
        if (actual_control !== expected)
            $fatal(1, "%s instr=%h expected control=%h got=%h",
                   description, word, expected, actual_control);
        if (illegal_instr &&
            ({branch_en, reg_write, mem_read, mem_write, ecall_req, ebreak_req} !== 6'b0))
            $fatal(1, "%s illegal instruction generated a side effect", description);

        checks = checks + 1;
        $display("PASS %04d: %s (instr=%h opcode=%b funct3=%b funct7=%b rs1=%02d rs2=%02d rd=%02d ctrl=%h)",
                 checks, description, instr, opcode, funct3, funct7, rs1, rs2, rd, actual_control);
        // Keep the VCD sample separate from the subsequent input change.
        #1;
    endtask

    initial begin
        #10000;
        $fatal(1, "Instruction decoder testbench timed out");
    end

    initial begin
        control_t expected;
        logic [31:0] word;

        if ($test$plusargs("dump")) begin
            $dumpfile("rv32im_instruction_decoder_tb.vcd");
            $dumpvars(0, rv32im_instruction_decoder_tb);
        end

        // One concrete instruction for every mnemonic in RV32I.
        check_decode(32'h89AB_C2B7, upper_control(0), "LUI");
        check_decode(32'h1234_5297, upper_control(1), "AUIPC");
        check_decode(32'h7FFF_F2EF, jump_control(0), "JAL");
        check_decode(32'hFE53_02E7, jump_control(1), "JALR");

        check_decode(32'hAA73_04E3, branch_control(), "BEQ");
        check_decode(32'hAA73_14E3, branch_control(), "BNE");
        check_decode(32'hAA73_44E3, branch_control(), "BLT");
        check_decode(32'hAA73_54E3, branch_control(), "BGE");
        check_decode(32'hAA73_64E3, branch_control(), "BLTU");
        check_decode(32'hAA73_74E3, branch_control(), "BGEU");

        check_decode(32'hFE53_0283, load_control(), "LB");
        check_decode(32'hFE53_1283, load_control(), "LH");
        check_decode(32'hFE53_2283, load_control(), "LW");
        check_decode(32'hFE53_4283, load_control(), "LBU");
        check_decode(32'hFE53_5283, load_control(), "LHU");
        check_decode(32'hFC73_04A3, store_control(), "SB");
        check_decode(32'hFC73_14A3, store_control(), "SH");
        check_decode(32'hFC73_24A3, store_control(), "SW");

        check_decode(32'hFE53_0293, alu_control(ALU_ADD,  1), "ADDI");
        check_decode(32'hFE53_2293, alu_control(ALU_SLT,  1), "SLTI");
        check_decode(32'hFE53_3293, alu_control(ALU_SLTU, 1), "SLTIU");
        check_decode(32'hFE53_4293, alu_control(ALU_XOR,  1), "XORI");
        check_decode(32'hFE53_6293, alu_control(ALU_OR,   1), "ORI");
        check_decode(32'hFE53_7293, alu_control(ALU_AND,  1), "ANDI");
        check_decode(32'h0113_1293, alu_control(ALU_SLL,  1), "SLLI");
        check_decode(32'h0113_5293, alu_control(ALU_SRL,  1), "SRLI");
        check_decode(32'h4113_5293, alu_control(ALU_SRA,  1), "SRAI");

        check_decode(32'h0073_02B3, alu_control(ALU_ADD,  0), "ADD");
        check_decode(32'h4073_02B3, alu_control(ALU_SUB,  0), "SUB");
        check_decode(32'h0073_12B3, alu_control(ALU_SLL,  0), "SLL");
        check_decode(32'h0073_22B3, alu_control(ALU_SLT,  0), "SLT");
        check_decode(32'h0073_32B3, alu_control(ALU_SLTU, 0), "SLTU");
        check_decode(32'h0073_42B3, alu_control(ALU_XOR,  0), "XOR");
        check_decode(32'h0073_52B3, alu_control(ALU_SRL,  0), "SRL");
        check_decode(32'h4073_52B3, alu_control(ALU_SRA,  0), "SRA");
        check_decode(32'h0073_62B3, alu_control(ALU_OR,   0), "OR");
        check_decode(32'h0073_72B3, alu_control(ALU_AND,  0), "AND");

        check_decode(32'h0273_02B3, mdu_control(MDU_MUL), "MUL");
        check_decode(32'h0273_12B3, mdu_control(MDU_MULH), "MULH");
        check_decode(32'h0273_22B3, mdu_control(MDU_MULHSU), "MULHSU");
        check_decode(32'h0273_32B3, mdu_control(MDU_MULHU), "MULHU");
        check_decode(32'h0273_42B3, mdu_control(MDU_DIV), "DIV");
        check_decode(32'h0273_52B3, mdu_control(MDU_DIVU), "DIVU");
        check_decode(32'h0273_62B3, mdu_control(MDU_REM), "REM");
        check_decode(32'h0273_72B3, mdu_control(MDU_REMU), "REMU");

        check_decode(32'h0FF0_000F, legal_default(), "FENCE");
        check_decode(32'h0000_0073, stop_control(0), "ECALL");
        check_decode(32'h0010_0073, stop_control(1), "EBREAK");

        // Legal hints, FENCE forward compatibility and explicitly unsupported
        // extensions. Raw register write intent remains valid for rd=x0;
        // v0.1's final execution guard suppresses that architectural write.
        check_decode(32'h0000_0013, alu_control(ALU_ADD, 1), "NOP ADDI x0");
        check_decode(32'h0073_0033, alu_control(ALU_ADD, 0), "ADD with rd x0");
        check_decode(32'h8330_000F, legal_default(), "FENCE TSO encoding");
        check_decode(32'hFFFF_8F8F, legal_default(), "FENCE reserved fields");
        check_decode(32'h0000_000F, legal_default(), "FENCE empty sets");
        check_decode(32'h0000_100F, invalid_control(), "unsupported FENCE.I");
        check_decode(32'h3001_10F3, invalid_control(), "unsupported CSRRW");
        check_decode(32'h0473_02B3, invalid_control(), "reserved OP funct7");
        check_decode(32'h0273_0033, mdu_control(MDU_MUL), "MUL with rd x0");
        check_decode(32'h3020_0073, invalid_control(), "unsupported MRET");
        check_decode(32'h0000_0000, invalid_control(), "all zero encoding");
        check_decode(32'hFFFF_FFFF, invalid_control(), "all ones encoding");
        check_decode(32'h0000_00XX, invalid_control(), "unknown opcode");
        check_decode(encode_fields(7'b000000x, 7, 6, 0, 5, 7'h33),
                     invalid_control(), "unknown OP funct7");
        check_decode(encode_fields(7'b000000x, 7, 6, 1, 5, 7'h13),
                     invalid_control(), "unknown shift funct7");
        check_decode(encode_fields(7'h55, 7, 6, 3'b0x0, 5, 7'h63),
                     invalid_control(), "unknown branch funct3");
        check_decode(encode_fields(7'b0000001, 7, 6, 3'b0x0, 5, 7'h33),
                     invalid_control(), "unknown M funct3");
        check_decode(encode_fields(7'b000000z, 7, 6, 3'b111, 5, 7'h33),
                     invalid_control(), "high impedance M funct7");
        check_decode(32'h0050_0093, alu_control(ALU_ADD, 1), "recovery after invalid decode");

        // Sweep every funct7/funct3 combination for both OP and OP-IMM.
        // The independent reference uses the shared numeric funct3 mapping
        // for legal base operations and overrides the two alternate encodings.
        for (integer f7 = 0; f7 < 128; f7 = f7 + 1) begin
            for (integer f3 = 0; f3 < 8; f3 = f3 + 1) begin
                expected = invalid_control();
                if (f7 == 0)
                    expected = alu_control({1'b0, f3[2:0]}, 0);
                else if (f7 == 1)
                    expected = mdu_control(f3[2:0]);
                else if (f7 == 32 && (f3 == 0 || f3 == 5))
                    expected = alu_control({1'b1, f3[2:0]}, 0);
                word = encode_fields(f7[6:0], 7, 6, f3[2:0], 5, 7'h33);
                check_decode(word, expected, $sformatf("OP sweep f7=%02h f3=%0d", f7[6:0], f3));

                expected = invalid_control();
                if (f3 != 1 && f3 != 5)
                    expected = alu_control({1'b0, f3[2:0]}, 1);
                else if (f7 == 0)
                    expected = alu_control({1'b0, f3[2:0]}, 1);
                else if (f3 == 5 && f7 == 32)
                    expected = alu_control(ALU_SRA, 1);
                word = encode_fields(f7[6:0], 7, 6, f3[2:0], 5, 7'h13);
                check_decode(word, expected, $sformatf("OP-IMM sweep f7=%02h f3=%0d", f7[6:0], f3));
            end
        end

        // Exhaust all funct3 values for the other restricted opcode classes.
        // Nonzero immediate fields ensure they are not mistaken for funct7.
        for (integer f3 = 0; f3 < 8; f3 = f3 + 1) begin
            expected = invalid_control();
            if (f3 != 2 && f3 != 3)
                expected = branch_control();
            check_decode(encode_fields(7'h55, 7, 6, f3[2:0], 5, 7'h63),
                         expected, $sformatf("BRANCH sweep f3=%0d", f3));

            expected = invalid_control();
            if (f3 == 0 || f3 == 1 || f3 == 2 || f3 == 4 || f3 == 5)
                expected = load_control();
            check_decode(encode_fields(7'h55, 7, 6, f3[2:0], 5, 7'h03),
                         expected, $sformatf("LOAD sweep f3=%0d", f3));

            expected = invalid_control();
            if (f3 <= 2)
                expected = store_control();
            check_decode(encode_fields(7'h55, 7, 6, f3[2:0], 5, 7'h23),
                         expected, $sformatf("STORE sweep f3=%0d", f3));

            expected = (f3 == 0) ? jump_control(1) : invalid_control();
            check_decode(encode_fields(7'h55, 7, 6, f3[2:0], 5, 7'h67),
                         expected, $sformatf("JALR sweep f3=%0d", f3));

            expected = (f3 == 0) ? legal_default() : invalid_control();
            check_decode(encode_fields(7'h55, 7, 6, f3[2:0], 5, 7'h0F),
                         expected, $sformatf("MISC-MEM sweep f3=%0d", f3));

            expected = (f3 == 0) ? stop_control(0) : invalid_control();
            check_decode(encode_fields(0, 0, 0, f3[2:0], 0, 7'h73),
                         expected, $sformatf("SYSTEM sweep f3=%0d", f3));
        end

        // Exercise every opcode outside the eleven supported opcode classes.
        for (integer op = 0; op < 128; op = op + 1) begin
            case (op[6:0])
                7'h37, 7'h17, 7'h6F, 7'h67, 7'h63, 7'h03,
                7'h23, 7'h13, 7'h33, 7'h0F, 7'h73: ;
                default: check_decode(encode_fields(7'h55, 7, 6, 3, 5, op[6:0]),
                                      invalid_control(), $sformatf("unsupported opcode %02h", op[6:0]));
            endcase
        end

        // ECALL and EBREAK differ only in bit 20. Every other single
        // payload-bit mutation must be rejected, including rd/rs1/funct3.
        for (integer bit_index = 7; bit_index < 32; bit_index = bit_index + 1) begin
            if (bit_index != 20) begin
                check_decode(32'h0000_0073 ^ (32'd1 << bit_index), invalid_control(),
                             $sformatf("ECALL corrupted bit %0d", bit_index));
                check_decode(32'h0010_0073 ^ (32'd1 << bit_index), invalid_control(),
                             $sformatf("EBREAK corrupted bit %0d", bit_index));
            end
        end
        check_decode(32'h0073_02B3, alu_control(ALU_ADD, 0), "final recovery ADD");

        if (checks != 2329)
            $fatal(1, "Expected 2329 checks, executed %0d", checks);
        $display("PASS: all %0d RV32IM instruction decoder checks passed.", checks);
        $finish;
    end
endmodule
