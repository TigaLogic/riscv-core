`timescale 1ns/1ps

module multicycle_decoder_tb;
    import control_pkg::*;
    import alu_op_pkg::*;
    import imm_sel_pkg::*;

    logic [31:0] instr;
    decoded_t rv32i, rv32im;
    integer checks = 0;
    integer m_encodings = 0;

    multicycle_decoder base (.instr(instr), .decoded(rv32i));
    multicycle_decoder #(.ENABLE_M(1)) extended (.instr(instr), .decoded(rv32im));

    // Independent opcode table. All unspecified encodings are illegal.
    function automatic decoded_t reference(input logic [31:0] word);
        decoded_t d;
        logic [2:0] f;
        logic [6:0] high;
        begin
            f = word[14:12];
            high = word[31:25];
            d = '0;
            d.instr_class = CLASS_ILLEGAL;
            d.rs1 = word[19:15];
            d.rs2 = word[24:20];
            d.rd = word[11:7];
            d.funct3 = f;
            case (word[6:0])
                7'h33, 7'h13: begin
                    if (word[6:0] == 7'h33 && high == 1) begin
                        d.instr_class = CLASS_MDU;
                        d.mdu_op = f;
                    end else if (high == 0 ||
                                 (high == 32 && (f == 5 || (f == 0 && word[5]))) ||
                                 (!word[5] && f != 1 && f != 5)) begin
                        d.instr_class = CLASS_ALU;
                        if (!word[5]) d.imm_sel = IMM_I;
                        case (f)
                            0: d.alu_op = (word[5] && word[30]) ? ALU_SUB : ALU_ADD;
                            1: d.alu_op = ALU_SLL;
                            2: d.alu_op = ALU_SLT;
                            3: d.alu_op = ALU_SLTU;
                            4: d.alu_op = ALU_XOR;
                            5: d.alu_op = word[30] ? ALU_SRA : ALU_SRL;
                            6: d.alu_op = ALU_OR;
                            7: d.alu_op = ALU_AND;
                        endcase
                    end
                end
                7'h03: if (f <= 2 || f == 4 || f == 5) begin
                    d.instr_class = CLASS_LOAD;
                    d.imm_sel = IMM_I;
                end
                7'h23: if (f <= 2) begin
                    d.instr_class = CLASS_STORE;
                    d.imm_sel = IMM_S;
                end
                7'h63: if (f <= 1 || f >= 4) begin
                    d.instr_class = CLASS_BRANCH;
                    d.imm_sel = IMM_B;
                    case (f)
                        0,1: d.alu_op = ALU_SUB;
                        4,5: d.alu_op = ALU_SLT;
                        6,7: d.alu_op = ALU_SLTU;
                    endcase
                end
                7'h67: if (f == 0) begin
                    d.instr_class = CLASS_JALR;
                    d.imm_sel = IMM_I;
                end
                7'h6f: begin d.instr_class = CLASS_JAL; d.imm_sel = IMM_J; end
                7'h17: begin d.instr_class = CLASS_AUIPC; d.imm_sel = IMM_U; end
                7'h37: begin d.instr_class = CLASS_LUI; d.imm_sel = IMM_U; end
                7'h0f: if (f == 0) d.instr_class = CLASS_FENCE;
                7'h73: case (word)
                    32'h0000_0073: d.instr_class = CLASS_ECALL;
                    32'h0010_0073: d.instr_class = CLASS_EBREAK;
                    default: ;
                endcase
                default: ;
            endcase
            d.legal = d.instr_class != CLASS_ILLEGAL;
            reference = d;
        end
    endfunction

    task automatic check_word(input logic [31:0] word);
        decoded_t expected;
        begin
            instr = word;
            #1;
            expected = reference(word);
            if (rv32im !== expected)
                $fatal(1, "RV32IM instr=%h got=%h expected=%h", word, rv32im, expected);
            if (expected.instr_class == CLASS_MDU) begin
                m_encodings = m_encodings + 1;
                expected.legal = 0;
                expected.instr_class = CLASS_ILLEGAL;
                expected.mdu_op = 0;
            end
            if (rv32i !== expected)
                $fatal(1, "RV32I instr=%h got=%h expected=%h", word, rv32i, expected);
            checks = checks + 1;
        end
    endtask

    initial begin
        // Distinct nonzero register fields also reject malformed SYSTEM words.
        for (integer op = 0; op < 128; op++)
            for (integer f = 0; f < 8; f++)
                for (integer hi = 0; hi < 128; hi++)
                    check_word({hi[6:0], 5'd31, 5'd17, f[2:0], 5'd9, op[6:0]});
        if (m_encodings != 8) $fatal(1, "Expected eight M encodings");
        for (integer sys = 0; sys < 4096; sys++)
            check_word({sys[11:0], 13'b0, 7'h73});
        check_word(32'h0000_0013); // NOP
        check_word(32'h0000_000f); // FENCE
        check_word(32'h0000_100f); // FENCE.I
        check_word(32'h0000_8067); // JALR x0,0(x1)
        if (checks != 135172) $fatal(1, "Incomplete decoder sweep");
        $display("PASS: 135172 decoder vectors, both M configurations");
        $finish;
    end
endmodule
