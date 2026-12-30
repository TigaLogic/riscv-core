`timescale 1ns/1ps

package decode_pkg;
    typedef struct packed {
        logic [31:0] pc, instr;
        logic fetch_error, illegal_instr, ecall_req, ebreak_req;
        logic [4:0] rs1, rs2, rd;
        logic uses_rs1, uses_rs2;
        logic [31:0] rs1_data, rs2_data, imm;
        logic [2:0] funct3;
        logic [3:0] alu_op;
        logic [1:0] alu_src_a;
        logic alu_src_b;
        logic [1:0] next_pc_sel, wb_sel;
        logic branch_en, reg_write, mem_read, mem_write;
        logic mdu_en;   // funct3 selects the RV32M operation
    } id_ex_t;
endpackage
