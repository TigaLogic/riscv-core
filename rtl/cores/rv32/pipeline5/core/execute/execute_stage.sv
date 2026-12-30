`timescale 1ns/1ps

// Combinational EX. The input operands include any upstream forwarding.
module execute_stage (
    input  logic rst_n, flush,
    input  logic in_valid,
    output logic in_ready,
    input  decode_pkg::id_ex_t decoded,
    output logic out_valid,
    input  logic out_ready,
    output execute_pkg::ex_mem_t executed,
    output logic redirect_valid,
    output logic [31:0] redirect_pc
);
    import decode_ctrl_pkg::*;

    logic [31:0] alu_a, alu_b, alu_result;
    logic branch_taken, target_misaligned, data_misaligned;
    wire [31:0] pc_plus4 = decoded.pc + 32'd4;
    assign in_ready = rst_n && !flush && out_ready;
    assign out_valid = rst_n && !flush && in_valid;

    assign alu_a = decoded.alu_src_a == ALU_SRC_A_PC ? decoded.pc :
                   decoded.alu_src_a == ALU_SRC_A_ZERO ? 32'b0 : decoded.rs1_data;
    assign alu_b = decoded.alu_src_b == ALU_SRC_B_IMM ? decoded.imm : decoded.rs2_data;

    alu integer_alu (
        .a(alu_a), .b(alu_b), .alu_op(decoded.alu_op), .alu_result(alu_result)
    );
    branch_unit compare (
        .rs1_data(decoded.rs1_data), .rs2_data(decoded.rs2_data),
        .funct3(decoded.funct3), .branch_en(decoded.branch_en), .branch_taken(branch_taken)
    );
    next_pc_logic resolve (
        .pc(decoded.pc), .pc_plus4(pc_plus4), .imm(decoded.imm), .alu_result(alu_result),
        .next_pc_sel(decoded.next_pc_sel), .branch_taken(branch_taken),
        .next_pc(redirect_pc), .target_misaligned(target_misaligned)
    );

    // Alignment uses the original request, before fault gating.
    load_store_unit alignment (
        .alu_result(alu_result), .rs2_data(decoded.rs2_data), .funct3(decoded.funct3),
        .mem_read(decoded.mem_read), .mem_write(decoded.mem_write), .dmem_rdata(32'b0),
        .dmem_addr(), .dmem_wdata(), .dmem_wstrb(), .load_result(), .misalign(data_misaligned)
    );

    wire active = out_valid && !decoded.fetch_error && !decoded.illegal_instr &&
                  !decoded.ecall_req && !decoded.ebreak_req;
    wire normal = active && !target_misaligned && !data_misaligned;
    wire taken = branch_taken || decoded.next_pc_sel == NEXT_PC_JAL ||
                 decoded.next_pc_sel == NEXT_PC_JALR;
    assign redirect_valid = normal && out_ready && taken;

    // Keep the attempted target/address for fault reporting. Loads complete in MEM.
    assign executed.pc = decoded.pc;
    assign executed.instr = decoded.instr;
    assign executed.next_pc = redirect_pc;
    assign executed.rd = decoded.rd;
    assign executed.reg_write = normal && decoded.reg_write && decoded.rd != 0;
    assign executed.result = decoded.wb_sel == WB_PC_PLUS4 ? pc_plus4 : alu_result;
    assign executed.mem_addr = alu_result;
    assign executed.store_data = decoded.rs2_data;
    assign executed.funct3 = decoded.funct3;
    assign executed.mem_read = normal && decoded.mem_read;
    assign executed.mem_write = normal && decoded.mem_write;
    assign executed.fetch_error = out_valid && decoded.fetch_error;
    assign executed.illegal_instr = out_valid && decoded.illegal_instr;
    assign executed.ecall_req = out_valid && decoded.ecall_req;
    assign executed.ebreak_req = out_valid && decoded.ebreak_req;
    assign executed.target_misaligned = active && target_misaligned;
    assign executed.load_misaligned = active && decoded.mem_read && data_misaligned;
    assign executed.store_misaligned = active && decoded.mem_write && data_misaligned;
endmodule
