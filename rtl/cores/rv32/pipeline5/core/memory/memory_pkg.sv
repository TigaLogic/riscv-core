`timescale 1ns/1ps

package memory_pkg;
    typedef struct packed {
        logic [31:0] pc, instr, next_pc;
        logic [4:0] rd;
        logic reg_write;
        logic [31:0] result;
        logic [31:0] mem_addr;
        logic [3:0] mem_rmask, mem_wstrb;
        logic [31:0] mem_rdata, mem_wdata;
        logic fetch_error, illegal_instr, ecall_req, ebreak_req;
        logic target_misaligned, load_misaligned, store_misaligned;
        logic load_access, store_access;
    } mem_wb_t;

    // Use the completed token: address range faults are discovered in MEM.
    function automatic logic has_fault(input mem_wb_t item);
        has_fault = item.fetch_error || item.illegal_instr || item.ecall_req ||
                    item.ebreak_req || item.target_misaligned || item.load_misaligned ||
                    item.store_misaligned || item.load_access || item.store_access;
    endfunction
endpackage
