`timescale 1ns/1ps

// RV32IM single-cycle datapath with separate Harvard memory interfaces.
module rv32im_core #(
    parameter logic [31:0] RESET_VECTOR = 32'h0000_0000
) (
    input  logic        clk,
    input  logic        rst,
    output logic [31:0] imem_addr,
    input  logic [31:0] imem_rdata,
    input  logic        imem_access_fault,
    output logic [31:0] dmem_addr,
    output logic        dmem_ren,
    output logic        dmem_wen,
    output logic [31:0] dmem_wdata,
    output logic [3:0]  dmem_wstrb,
    input  logic [31:0] dmem_rdata,
    input  logic        dmem_access_fault,
    output logic        halted,
    output logic        fault,
    output logic [3:0]  stop_reason,
    output logic [31:0] debug_pc,
    output logic        commit_valid,
    output logic [31:0] commit_pc,
    output logic [31:0] commit_instr,
    output logic [31:0] commit_next_pc,
    output logic        commit_reg_write,
    output logic [4:0]  commit_rd,
    output logic [31:0] commit_wdata
);
    import decode_ctrl_pkg::*;
    import core_status_pkg::*;

    logic [31:0] pc, pc_plus4, next_pc, instr;
    logic [4:0] rs1, rs2, rd;
    logic [2:0] funct3, imm_sel, mdu_op;
    logic [3:0] alu_op;
    logic [1:0] alu_src_a, wb_sel, next_pc_sel;
    logic alu_src_b, exec_sel, branch_en, reg_write, mem_read, mem_write;
    logic illegal_instr, ecall_req, ebreak_req;
    logic [31:0] rs1_data, rs2_data, imm, alu_a, alu_b, alu_result, load_result, wb_data;
    logic [31:0] mdu_result, exec_result;
    logic branch_taken, target_misaligned, misalign;
    logic [3:0] reason_now;
    logic fault_now, stop_now, execute_en, pc_en, rf_we;

    assign imem_addr = pc;
    assign debug_pc = pc;
    assign instr = imem_rdata;
    assign pc_plus4 = pc + 32'd4;

    program_counter #(.RESET_VECTOR(RESET_VECTOR)) pc_reg (
        .clk(clk), .rst(rst), .pc_en(pc_en), .next_pc(next_pc), .pc(pc)
    );

    rv32im_instruction_decoder decoder (
        .instr(instr), .opcode(), .funct3(funct3), .funct7(), .rs1(rs1), .rs2(rs2), .rd(rd),
        .alu_op(alu_op), .imm_sel(imm_sel), .alu_src_a(alu_src_a), .alu_src_b(alu_src_b),
        .exec_sel(exec_sel), .mdu_op(mdu_op), .wb_sel(wb_sel), .next_pc_sel(next_pc_sel), .branch_en(branch_en),
        .reg_write(reg_write), .mem_read(mem_read), .mem_write(mem_write),
        .illegal_instr(illegal_instr), .ecall_req(ecall_req), .ebreak_req(ebreak_req)
    );

    register_file rf (
        .clk(clk), .reg_write(rf_we), .rs1(rs1), .rs2(rs2), .rd(rd),
        .wb_data(wb_data), .rs1_data(rs1_data), .rs2_data(rs2_data)
    );

    immediate_generator immgen (.instr(instr), .imm_sel(imm_sel), .imm(imm));

    always @* begin
        case (alu_src_a)
            ALU_SRC_A_RS1: alu_a = rs1_data;
            ALU_SRC_A_PC:  alu_a = pc;
            default:       alu_a = 32'b0;
        endcase
    end
    assign alu_b = alu_src_b == ALU_SRC_B_IMM ? imm : rs2_data;

    alu alu_unit (.a(alu_a), .b(alu_b), .alu_op(alu_op), .alu_result(alu_result));
    mdu mdu_unit (.a(rs1_data), .b(rs2_data), .mdu_op(mdu_op), .mdu_result(mdu_result));

    // Only integer execution write-back selects between ALU and MDU.
    // The LSU effective address and JALR target retain the raw ALU result.
    assign exec_result = (exec_sel == EXEC_MDU) ? mdu_result : alu_result;

    branch_unit compare (
        .rs1_data(rs1_data), .rs2_data(rs2_data), .funct3(funct3),
        .branch_en(branch_en), .branch_taken(branch_taken)
    );
    next_pc_logic next_address (
        .pc(pc), .pc_plus4(pc_plus4), .imm(imm), .alu_result(alu_result),
        .next_pc_sel(next_pc_sel), .branch_taken(branch_taken), .next_pc(next_pc),
        .target_misaligned(target_misaligned)
    );
    load_store_unit lsu (
        .alu_result(alu_result), .rs2_data(rs2_data), .funct3(funct3),
        .mem_read(mem_read), .mem_write(mem_write), .dmem_rdata(dmem_rdata),
        .dmem_addr(dmem_addr), .dmem_wdata(dmem_wdata), .dmem_wstrb(dmem_wstrb),
        .load_result(load_result), .misalign(misalign)
    );

    always @* begin
        case (wb_sel)
            WB_EXEC:     wb_data = exec_result;
            WB_LOAD:     wb_data = load_result;
            WB_PC_PLUS4: wb_data = pc_plus4;
            default:     wb_data = 32'b0;
        endcase
    end

    // Current instruction-fetch errors precede decode; alignment precedes
    // data range errors. The selected transfer target is checked at its
    // issuing instruction. An aligned out-of-range target faults on fetch.
    always @* begin
        if (|pc[1:0])
            reason_now = STOP_PC_MISALIGN;
        else if (imem_access_fault)
            reason_now = STOP_IMEM_ACCESS;
        else if (illegal_instr)
            reason_now = STOP_ILLEGAL;
        else if (target_misaligned)
            reason_now = STOP_TARGET_MISALIGN;
        else if (mem_read && misalign)
            reason_now = STOP_LOAD_MISALIGN;
        else if (mem_write && misalign)
            reason_now = STOP_STORE_MISALIGN;
        else if (mem_read && dmem_access_fault)
            reason_now = STOP_LOAD_ACCESS;
        else if (mem_write && dmem_access_fault)
            reason_now = STOP_STORE_ACCESS;
        else if (ecall_req)
            reason_now = STOP_ECALL;
        else if (ebreak_req)
            reason_now = STOP_EBREAK;
        else
            reason_now = STOP_NONE;
    end

    assign stop_now = (reason_now == STOP_ECALL) || (reason_now == STOP_EBREAK);
    assign fault_now = (reason_now != STOP_NONE) && !stop_now;

    // Both memory range faults and LSU alignment use raw requests/address.
    // No qualified enable or read data participates in this guard.
    assign execute_en = !rst && !halted && !fault_now && !stop_now;
    assign pc_en = execute_en;
    assign rf_we = execute_en && reg_write && (rd != 5'b0);
    assign dmem_ren = execute_en && mem_read;
    assign dmem_wen = execute_en && mem_write;

    always_ff @(posedge clk) begin
        if (rst) begin
            halted <= 1'b0;
            fault <= 1'b0;
            stop_reason <= STOP_NONE;
            commit_valid <= 1'b0;
            commit_pc <= 32'b0;
            commit_instr <= 32'b0;
            commit_next_pc <= 32'b0;
            commit_reg_write <= 1'b0;
            commit_rd <= 5'b0;
            commit_wdata <= 32'b0;
        end else begin
            if (!halted && (fault_now || stop_now)) begin
                halted <= 1'b1;
                fault <= fault_now;
                stop_reason <= reason_now;
            end

            commit_valid <= execute_en;
            if (execute_en) begin
                commit_pc <= pc;
                commit_instr <= instr;
                commit_next_pc <= next_pc;
                commit_reg_write <= rf_we;
                commit_rd <= rf_we ? rd : 5'b0;
                commit_wdata <= rf_we ? wb_data : 32'b0;
            end
        end
    end
endmodule
