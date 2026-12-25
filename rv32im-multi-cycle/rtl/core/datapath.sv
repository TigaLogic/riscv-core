`timescale 1ns/1ps

module datapath #(
    parameter logic [31:0] RESET_PC = control_pkg::RESET_PC
) (
    input logic clk, rst_n,
    input control_pkg::ctrl_t ctrl,
    input control_pkg::decoded_t decoded,
    input logic [31:0] imem_rdata, dmem_rdata, mdu_result,
    output logic [31:0] pc, instr_pc, instr, alu_result, aluout, a, b,
    output logic [31:0] dmem_wdata,
    output logic [3:0] dmem_wstrb,
    output logic data_misalign, target_misalign, branch_taken,
    output control_pkg::retire_t retire_data
);
    import control_pkg::*;

    logic [31:0] rs1_data, rs2_data, imm, alu_a, alu_b;
    logic [31:0] next_pc, wb_data, mdr, mdu_result_q;
    logic [31:0] load_result;
    logic [3:0] load_mask;
    logic rf_we;
    state_t lsu_phase;

    program_counter #(.RESET_VECTOR(RESET_PC)) pc_reg (
        .clk(clk), .rst(!rst_n), .pc_en(ctrl.pc_write), .next_pc(next_pc), .pc(pc)
    );

    // Save the fetch address on the same edge that advances the physical PC.
    // Unreset values must be captured before use, including after a restart.
    always_ff @(posedge clk) begin
        if (rst_n) begin
            if (ctrl.instr_pc_write) instr_pc <= pc;
            if (ctrl.ir_write) instr <= imem_rdata;
            if (ctrl.ab_write) begin
                a <= rs1_data;
                b <= rs2_data;
            end
            if (ctrl.aluout_write) aluout <= alu_result;
            if (ctrl.mdr_write) mdr <= dmem_rdata;
            if (ctrl.mdu_result_write) mdu_result_q <= mdu_result;
        end
    end

    assign rf_we = rst_n && ctrl.reg_write && decoded.rd != 0;
    register_file rf (
        .clk(clk), .reg_write(rf_we), .rs1(decoded.rs1), .rs2(decoded.rs2),
        .rd(decoded.rd), .wb_data(wb_data), .rs1_data(rs1_data), .rs2_data(rs2_data)
    );
    immediate_generator immgen (
        .instr(instr), .imm_sel(decoded.imm_sel), .imm(imm)
    );

    always @* begin
        case (ctrl.alu_src_a)
            A_PC:       alu_a = pc;
            A_INSTR_PC: alu_a = instr_pc;
            A_REG:      alu_a = a;
            A_ZERO:     alu_a = 0;
            default:    alu_a = 0;
        endcase
        case (ctrl.alu_src_b)
            B_REG:  alu_b = b;
            B_IMM:  alu_b = imm;
            B_FOUR: alu_b = 4;
            default: alu_b = 0;
        endcase
    end

    alu shared_alu (
        .a(alu_a), .b(alu_b), .alu_op(ctrl.alu_op), .alu_result(alu_result)
    );

    // EX_BRANCH uses SUB for equality and SLT/SLTU for ordered comparisons.
    // ALUOut still holds the target calculated on the preceding edge.
    always @* begin
        branch_taken = 1'b0;
        if (decoded.legal && decoded.instr_class == CLASS_BRANCH) begin
            case (decoded.funct3)
                3'b000: branch_taken = (alu_result == 0);
                3'b001: branch_taken = (alu_result != 0);
                3'b100, 3'b110: branch_taken = alu_result[0];
                3'b101, 3'b111: branch_taken = !alu_result[0];
                default: ;
            endcase
        end
    end

    // The controller checks this candidate before granting pc_write.
    always @* begin
        case (ctrl.pc_src)
            PC_ALU:           next_pc = alu_result;
            PC_ALUOUT:        next_pc = aluout;
            PC_JALR_ALIGNED:  next_pc = {alu_result[31:1], 1'b0};
            default:          next_pc = pc;
        endcase
    end
    assign target_misalign = |next_pc[1:0];

    // Translate control intent into the LSU's combinational phase.
    // EX_MEM uses the live sum even when validation blocks aluout_write.
    always @* begin
        lsu_phase = S_EX_MEM;
        if (ctrl.wb_src == WB_LOAD_EXTRACT)
            lsu_phase = S_WB_LOAD;
        else if (ctrl.dmem_en || ctrl.mdr_write)
            lsu_phase = S_MEM_RD_REQ;
        if (ctrl.dmem_we)
            lsu_phase = S_MEM_WR;
    end

    multicycle_lsu lsu (
        .decoded(decoded), .state(lsu_phase), .alu_result(alu_result),
        .aluout(aluout), .b(b), .mdr(mdr),
        .write_allowed(rst_n && ctrl.dmem_en && ctrl.dmem_we),
        .dmem_addr(), .dmem_wdata(dmem_wdata), .dmem_wstrb(dmem_wstrb),
        .load_result(load_result), .load_mask(load_mask), .data_misalign(data_misalign)
    );

    always @* begin
        case (ctrl.wb_src)
            WB_ALUOUT:       wb_data = aluout;
            WB_LOAD_EXTRACT: wb_data = load_result;
            WB_ALU_LINK:     wb_data = alu_result;
            WB_MDU_RESULT:   wb_data = mdu_result_q;
            default:         wb_data = 0;
        endcase
    end

    // The Core supplies validity and order. Payload is sampled before NBA.
    always @* begin
        retire_data = '0;
        retire_data.retire_pc = instr_pc;
        retire_data.retire_instr = instr;
        retire_data.retire_next_pc = (rst_n && ctrl.pc_write) ? next_pc : pc;
        retire_data.retire_rd_we = rf_we;
        retire_data.retire_rd_addr = rf_we ? decoded.rd : 5'b0;
        retire_data.retire_rd_data = rf_we ? wb_data : 32'b0;
        // Only the masks qualify the memory payload. The commit address is
        // always the saved byte address, never a later shared-ALU operation.
        retire_data.retire_mem_addr = aluout;
        retire_data.retire_mem_rmask = rst_n ? load_mask : 4'b0;
        retire_data.retire_mem_wstrb = dmem_wstrb;
        retire_data.retire_mem_rdata = mdr;
        retire_data.retire_mem_wdata = dmem_wdata;
    end
endmodule
