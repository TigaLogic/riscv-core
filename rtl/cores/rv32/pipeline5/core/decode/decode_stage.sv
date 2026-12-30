`timescale 1ns/1ps

// Combinational ID between the IF/ID and ID/EX elastic registers.
module decode_stage #(
    parameter bit ENABLE_M = 1'b0
) (
    input  logic clk, rst_n, flush,
    input  logic in_valid,
    output logic in_ready,
    input  logic [31:0] in_pc, in_instr,
    input  logic in_error,
    output logic out_valid,
    input  logic out_ready,
    output decode_pkg::id_ex_t decoded,
    input  logic wb_fire, wb_reg_write,
    input  logic [4:0] wb_rd,
    input  logic [31:0] wb_data
);
    import decode_ctrl_pkg::*;

    logic [6:0] opcode;
    logic [4:0] rs1, rs2, rd;
    logic [2:0] imm_sel;
    logic [31:0] rf_a, rf_b;
    logic exec_sel, base_illegal;
    logic illegal, ecall, ebreak, reg_write, mem_read, mem_write, branch_en;
    logic [1:0] next_pc_sel;

    assign out_valid = rst_n && !flush && in_valid;
    assign in_ready = rst_n && !flush && out_ready;

    rv32im_instruction_decoder decoder (
        .instr(in_instr), .opcode(opcode), .funct3(decoded.funct3), .funct7(),
        .rs1(rs1), .rs2(rs2), .rd(rd), .alu_op(decoded.alu_op),
        .imm_sel(imm_sel), .alu_src_a(decoded.alu_src_a), .alu_src_b(decoded.alu_src_b),
        .exec_sel(exec_sel), .mdu_op(), .wb_sel(decoded.wb_sel), .next_pc_sel(next_pc_sel),
        .branch_en(branch_en), .reg_write(reg_write), .mem_read(mem_read),
        .mem_write(mem_write), .illegal_instr(base_illegal),
        .ecall_req(ecall), .ebreak_req(ebreak)
    );
    // Without the MDU, its encodings are ordinary illegal instructions.
    assign illegal = base_illegal || (exec_sel == EXEC_MDU && !ENABLE_M);
    immediate_generator immediates (.instr(in_instr), .imm_sel(imm_sel), .imm(decoded.imm));

    // An older WB may commit while ID is stalled or flushed.
    wire write = rst_n && wb_fire && wb_reg_write && wb_rd != 0;
    register_file rf (
        .clk(clk), .reg_write(write), .rs1(rs1), .rs2(rs2), .rd(wb_rd),
        .wb_data(wb_data), .rs1_data(rf_a), .rs2_data(rf_b)
    );

    assign decoded.pc = in_pc;
    assign decoded.instr = in_instr;
    assign decoded.rs1 = rs1;
    assign decoded.rs2 = rs2;
    assign decoded.rd = rd;
    assign decoded.fetch_error = out_valid && in_error;
    wire decode_valid = out_valid && !in_error;
    assign decoded.illegal_instr = decode_valid && illegal;
    assign decoded.ecall_req = decode_valid && ecall;
    assign decoded.ebreak_req = decode_valid && ebreak;
    wire execute = decode_valid && !illegal && !ecall && !ebreak;
    assign decoded.reg_write = execute && reg_write && rd != 0;
    assign decoded.mem_read = execute && mem_read;
    assign decoded.mem_write = execute && mem_write;
    assign decoded.branch_en = execute && branch_en;
    assign decoded.mdu_en = execute && exec_sel == EXEC_MDU;
    assign decoded.next_pc_sel = execute ? next_pc_sel : NEXT_PC_SEQ;

    // Store data uses rs2 even though address generation selects an immediate.
    assign decoded.uses_rs2 = execute && (opcode == 7'h33 || branch_en || mem_write);
    assign decoded.uses_rs1 = decoded.uses_rs2 ||
        (execute && (opcode == 7'h13 || mem_read || next_pc_sel == NEXT_PC_JALR));
    assign decoded.rs1_data = !decoded.uses_rs1 ? 32'b0 :
                              (write && wb_rd == rs1 ? wb_data : rf_a);
    assign decoded.rs2_data = !decoded.uses_rs2 ? 32'b0 :
                              (write && wb_rd == rs2 ? wb_data : rf_b);
endmodule
