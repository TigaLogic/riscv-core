`timescale 1ns/1ps

module multicycle_decoder #(
    parameter bit ENABLE_M = control_pkg::ENABLE_M
) (
    input logic [31:0] instr,
    output control_pkg::decoded_t decoded
);
    import control_pkg::*;
    import alu_op_pkg::*;
    import decode_ctrl_pkg::*;

    logic [6:0] opcode;
    logic [2:0] funct3, imm_sel, mdu_op;
    logic [4:0] rs1, rs2, rd;
    logic [3:0] alu_op;
    logic exec_sel, illegal_instr, ecall_req, ebreak_req;

    // Use the existing legality checks, but leave all side effects to the FSM.
    rv32im_instruction_decoder base (
        .instr(instr), .opcode(opcode), .funct3(funct3), .funct7(),
        .rs1(rs1), .rs2(rs2), .rd(rd), .alu_op(alu_op), .imm_sel(imm_sel),
        .exec_sel(exec_sel), .mdu_op(mdu_op), .illegal_instr(illegal_instr),
        .ecall_req(ecall_req), .ebreak_req(ebreak_req),
        .alu_src_a(), .alu_src_b(), .wb_sel(), .next_pc_sel(),
        .branch_en(), .reg_write(), .mem_read(), .mem_write()
    );

    always @* begin
        decoded = '0;
        decoded.rs1 = rs1;
        decoded.rs2 = rs2;
        decoded.rd = rd;
        decoded.funct3 = funct3;
        decoded.alu_op = alu_op;
        decoded.imm_sel = imm_sel;
        decoded.instr_class = CLASS_ILLEGAL;

        if (!illegal_instr) begin
            if (exec_sel == EXEC_MDU) begin
                if (ENABLE_M) begin
                    decoded.instr_class = CLASS_MDU;
                    decoded.mdu_op = mdu_op;
                end
            end else begin
                case (opcode)
                    7'h33, 7'h13: decoded.instr_class = CLASS_ALU;
                    7'h03: decoded.instr_class = CLASS_LOAD;
                    7'h23: decoded.instr_class = CLASS_STORE;
                    7'h63: begin
                        decoded.instr_class = CLASS_BRANCH;
                        // The branch target is computed in a separate ADD cycle.
                        case (funct3[2:1])
                            2'b10: decoded.alu_op = ALU_SLT;
                            2'b11: decoded.alu_op = ALU_SLTU;
                            default: decoded.alu_op = ALU_SUB;
                        endcase
                    end
                    7'h6f: decoded.instr_class = CLASS_JAL;
                    7'h67: decoded.instr_class = CLASS_JALR;
                    7'h37: decoded.instr_class = CLASS_LUI;
                    7'h17: decoded.instr_class = CLASS_AUIPC;
                    7'h0f: decoded.instr_class = CLASS_FENCE;
                    7'h73: begin
                        if (ecall_req) decoded.instr_class = CLASS_ECALL;
                        if (ebreak_req) decoded.instr_class = CLASS_EBREAK;
                    end
                    default: ;
                endcase
            end
        end
        decoded.legal = decoded.instr_class != CLASS_ILLEGAL;
    end
endmodule
