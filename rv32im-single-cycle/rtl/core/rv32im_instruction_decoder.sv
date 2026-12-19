`timescale 1ns/1ps

// RV32IM extension of the validated RV32I decoder. Only valid M-extension
// OP encodings override its safe illegal-instruction control defaults.
module rv32im_instruction_decoder (
    input  logic [31:0] instr,
    output logic [6:0]  opcode,
    output logic [2:0]  funct3,
    output logic [6:0]  funct7,
    output logic [4:0]  rs1,
    output logic [4:0]  rs2,
    output logic [4:0]  rd,
    output logic [3:0]  alu_op,
    output logic [2:0]  imm_sel,
    output logic [1:0]  alu_src_a,
    output logic        alu_src_b,
    output logic        exec_sel,
    output logic [2:0]  mdu_op,
    output logic [1:0]  wb_sel,
    output logic [1:0]  next_pc_sel,
    output logic        branch_en,
    output logic        reg_write,
    output logic        mem_read,
    output logic        mem_write,
    output logic        illegal_instr,
    output logic        ecall_req,
    output logic        ebreak_req
);
    import decode_ctrl_pkg::*;
    import mdu_op_pkg::*;

    logic base_exec_sel, base_reg_write, base_illegal_instr;
    logic valid_m;

    instruction_decoder base_decoder (
        .instr(instr), .opcode(opcode), .funct3(funct3), .funct7(funct7),
        .rs1(rs1), .rs2(rs2), .rd(rd), .alu_op(alu_op), .imm_sel(imm_sel),
        .alu_src_a(alu_src_a), .alu_src_b(alu_src_b), .exec_sel(base_exec_sel),
        .wb_sel(wb_sel), .next_pc_sel(next_pc_sel), .branch_en(branch_en),
        .reg_write(base_reg_write), .mem_read(mem_read), .mem_write(mem_write),
        .illegal_instr(base_illegal_instr), .ecall_req(ecall_req), .ebreak_req(ebreak_req)
    );

    always @* begin
        valid_m = 1'b0;
        if (opcode == 7'b0110011 && funct7 == 7'b0000001) begin
            case (funct3)
                MDU_MUL, MDU_MULH, MDU_MULHSU, MDU_MULHU,
                MDU_DIV, MDU_DIVU, MDU_REM, MDU_REMU: valid_m = 1'b1;
                default: ;
            endcase
        end
    end

    // The baseline rejects these encodings with WB_EXEC, sequential PC,
    // RS1/RS2 operands and all memory/branch/stop requests deasserted.
    // Extension decode enables the MDU and register write for that case.
    assign exec_sel      = valid_m ? EXEC_MDU : base_exec_sel;
    assign mdu_op        = valid_m ? funct3 : MDU_MUL;
    assign reg_write     = valid_m || base_reg_write;
    assign illegal_instr = !valid_m && base_illegal_instr;
endmodule
