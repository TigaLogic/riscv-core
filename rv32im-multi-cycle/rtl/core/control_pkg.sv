`timescale 1ns/1ps

package control_pkg;
    localparam logic [31:0] RESET_PC = 32'h0000_0000;
    localparam logic [31:0] IMEM_BASE = 32'h0000_0000;
    localparam logic [31:0] DMEM_BASE = 32'h0001_0000;
    localparam integer IMEM_ADDR_WIDTH = 13;
    localparam integer DMEM_ADDR_WIDTH = 13;
    localparam bit ENABLE_M = 1'b0;
    localparam bit ENABLE_BENCH_MMIO = 1'b0;

    // Logical debug codes, independent of physical FSM recoding.
    typedef enum logic [4:0] {
        S_IF_REQ = 0, S_IF_CAPTURE = 1, S_ID = 2,
        S_EX_ALU = 3, S_EX_MEM = 4, S_EX_BRANCH_TARGET = 5, S_EX_BRANCH = 6,
        S_EX_JAL = 7, S_EX_JALR = 8, S_EX_UPPER = 9,
        S_MEM_RD_REQ = 10, S_MEM_RD_CAPTURE = 11, S_MEM_WR = 12,
        S_WB_ALU = 13, S_WB_LOAD = 14, S_WB_LINK = 15, S_WB_MDU = 16,
        S_MDU_START = 17, S_MDU_WAIT = 18, S_FAULT = 19
    } state_t;

    typedef enum logic [3:0] {
        NONE, ILLEGAL_INSTR, INSTR_ACCESS, INSTR_MISALIGNED,
        LOAD_ACCESS, LOAD_MISALIGNED, STORE_ACCESS, STORE_MISALIGNED,
        ECALL, EBREAK, INTERNAL_STATE
    } fault_cause_t;

    typedef enum logic [3:0] {
        CLASS_ILLEGAL, CLASS_ALU, CLASS_LOAD, CLASS_STORE, CLASS_BRANCH,
        CLASS_JAL, CLASS_JALR, CLASS_LUI, CLASS_AUIPC, CLASS_FENCE,
        CLASS_ECALL, CLASS_EBREAK, CLASS_MDU
    } instr_class_t;

    typedef enum logic [1:0] {A_PC, A_INSTR_PC, A_REG, A_ZERO} alu_src_a_t;
    typedef enum logic [1:0] {B_REG, B_IMM, B_FOUR} alu_src_b_t;
    typedef enum logic [1:0] {PC_ALU, PC_ALUOUT, PC_JALR_ALIGNED} pc_src_t;
    typedef enum logic [1:0] {WB_ALUOUT, WB_LOAD_EXTRACT, WB_ALU_LINK, WB_MDU_RESULT} wb_src_t;

    // alu_op, imm_sel and mdu_op follow the Lab 01 packages.
    // The class determines whether funct3 describes a branch, load or store.
    typedef struct packed {
        logic legal;
        instr_class_t instr_class;
        logic [4:0] rs1, rs2, rd;
        logic [2:0] funct3;
        logic [3:0] alu_op;
        logic [2:0] imm_sel, mdu_op;
    } decoded_t;

    typedef struct packed {
        logic pc_write, instr_pc_write, ir_write, ab_write;
        logic aluout_write, mdr_write, mdu_result_write, reg_write;
        logic imem_en, dmem_en, dmem_we, mdu_start;
        alu_src_a_t alu_src_a;
        alu_src_b_t alu_src_b;
        logic [3:0] alu_op;
        pc_src_t pc_src;
        wb_src_t wb_src;
        logic [2:0] mdu_op;
    } ctrl_t;

    typedef struct packed {
        logic fault;
        fault_cause_t fault_cause;
        logic [31:0] fault_pc, fault_instr, fault_addr;
        logic fault_instr_valid;
    } fault_t;

    typedef struct packed {
        logic [31:0] debug_pc, debug_instr_pc, debug_instr;
        state_t debug_state;
    } debug_t;

    typedef struct packed {
        logic retire_valid;
        logic [63:0] retire_order;
        logic [31:0] retire_pc, retire_instr, retire_next_pc;
        logic retire_rd_we;
        logic [4:0] retire_rd_addr;
        logic [31:0] retire_rd_data;
        logic [31:0] retire_mem_addr;
        logic [3:0] retire_mem_rmask, retire_mem_wstrb;
        logic [31:0] retire_mem_rdata, retire_mem_wdata;
    } retire_t;
endpackage
