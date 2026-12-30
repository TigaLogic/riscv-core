`timescale 1ns/1ps

package execute_pkg;
    typedef struct packed {
        logic [31:0] pc, instr, next_pc;
        logic [4:0] rd;
        logic reg_write;
        logic [31:0] result;
        logic [31:0] mem_addr, store_data;
        logic [2:0] funct3;
        logic mem_read, mem_write;
        logic fetch_error, illegal_instr, ecall_req, ebreak_req;
        logic target_misaligned, load_misaligned, store_misaligned;
    } ex_mem_t;
endpackage
