`timescale 1ns/1ps

module control_unit (
    input logic clk, rst_n,
    input control_pkg::decoded_t decoded,
    input logic fetch_valid, data_valid, data_misalign, target_misalign,
    input logic branch_taken, mdu_busy, mdu_done,
    output control_pkg::state_t state, next_state,
    output control_pkg::ctrl_t ctrl,
    output logic retire_valid,
    output control_pkg::fault_cause_t fault_event
);
    import control_pkg::*;
    import alu_op_pkg::*;
    import imm_sel_pkg::*;

    // Only the state is registered. The Core latches first-fault metadata.
    always_ff @(posedge clk) begin
        if (!rst_n)
            state <= S_IF_REQ;
        else
            state <= next_state;
    end

    // The decoder is the single authority for ENABLE_M and encoding validity.
    always @* begin
        next_state = S_IF_REQ;
        fault_event = NONE;
        if (rst_n) begin
            case (state)
                S_IF_REQ: begin
                    // (PC + 4)[1:0] == PC[1:0] for every RV32 address.
                    if (target_misalign)
                        fault_event = INSTR_MISALIGNED;
                    else if (!fetch_valid)
                        fault_event = INSTR_ACCESS;
                    else
                        next_state = S_IF_CAPTURE;
                end
                S_IF_CAPTURE: next_state = S_ID;
                S_ID: begin
                    if (!decoded.legal)
                        fault_event = ILLEGAL_INSTR;
                    else begin
                        case (decoded.instr_class)
                            CLASS_ALU: next_state = S_EX_ALU;
                            CLASS_LOAD, CLASS_STORE: next_state = S_EX_MEM;
                            CLASS_BRANCH: next_state = S_EX_BRANCH_TARGET;
                            CLASS_JAL: next_state = S_EX_JAL;
                            CLASS_JALR: next_state = S_EX_JALR;
                            CLASS_LUI, CLASS_AUIPC: next_state = S_EX_UPPER;
                            CLASS_FENCE: next_state = S_IF_REQ;
                            CLASS_ECALL: fault_event = ECALL;
                            CLASS_EBREAK: fault_event = EBREAK;
                            CLASS_MDU: next_state = S_MDU_START;
                            default: fault_event = ILLEGAL_INSTR;
                        endcase
                    end
                end
                S_EX_ALU, S_EX_UPPER: next_state = S_WB_ALU;
                S_EX_MEM: begin
                    if (decoded.instr_class == CLASS_LOAD) begin
                        if (data_misalign) fault_event = LOAD_MISALIGNED;
                        else if (!data_valid) fault_event = LOAD_ACCESS;
                        else next_state = S_MEM_RD_REQ;
                    end else if (decoded.instr_class == CLASS_STORE) begin
                        if (data_misalign) fault_event = STORE_MISALIGNED;
                        else if (!data_valid) fault_event = STORE_ACCESS;
                        else next_state = S_MEM_WR;
                    end else fault_event = INTERNAL_STATE;
                end
                S_EX_BRANCH_TARGET: next_state = S_EX_BRANCH;
                S_EX_BRANCH: begin
                    if (branch_taken && target_misalign)
                        fault_event = INSTR_MISALIGNED;
                end
                S_EX_JAL, S_EX_JALR: begin
                    if (target_misalign) fault_event = INSTR_MISALIGNED;
                    else next_state = S_WB_LINK;
                end
                // Recheck range on the saved address before the bus edge.
                S_MEM_RD_REQ: begin
                    if (data_valid) next_state = S_MEM_RD_CAPTURE;
                    else fault_event = LOAD_ACCESS;
                end
                S_MEM_RD_CAPTURE: next_state = S_WB_LOAD;
                S_MEM_WR: if (!data_valid) fault_event = STORE_ACCESS;
                S_WB_ALU, S_WB_LOAD, S_WB_LINK, S_WB_MDU: next_state = S_IF_REQ;
                S_MDU_START: begin
                    if (mdu_busy) next_state = S_MDU_START;
                    else next_state = S_MDU_WAIT;
                end
                S_MDU_WAIT: begin
                    if (mdu_done) next_state = S_WB_MDU;
                    else next_state = S_MDU_WAIT;
                end
                S_FAULT: next_state = S_FAULT;
                default: fault_event = INTERNAL_STATE;
            endcase
            if (fault_event != NONE)
                next_state = S_FAULT;
        end
    end

    // Selectors depend only on state and IR. Keep the candidate address and
    // comparison stable when a flag vetoes the corresponding write.
    always @* begin
        ctrl = '0;
        ctrl.alu_src_a = A_REG;
        ctrl.alu_src_b = B_REG;
        ctrl.alu_op = ALU_ADD;
        ctrl.pc_src = PC_ALU;
        ctrl.wb_src = WB_ALUOUT;
        case (state)
            S_IF_REQ: begin
                ctrl.alu_src_a = A_PC;
                ctrl.alu_src_b = B_FOUR;
            end
            S_EX_ALU: begin
                if (decoded.imm_sel == IMM_I) ctrl.alu_src_b = B_IMM;
                ctrl.alu_op = decoded.alu_op;
            end
            S_EX_MEM: ctrl.alu_src_b = B_IMM;
            S_EX_BRANCH_TARGET, S_EX_JAL: begin
                ctrl.alu_src_a = A_INSTR_PC;
                ctrl.alu_src_b = B_IMM;
            end
            S_EX_BRANCH: begin
                ctrl.alu_op = decoded.alu_op;
                ctrl.pc_src = PC_ALUOUT;
            end
            S_EX_JALR: begin
                ctrl.alu_src_b = B_IMM;
                ctrl.pc_src = PC_JALR_ALIGNED;
            end
            S_EX_UPPER: begin
                if (decoded.instr_class == CLASS_LUI) ctrl.alu_src_a = A_ZERO;
                else ctrl.alu_src_a = A_INSTR_PC;
                ctrl.alu_src_b = B_IMM;
            end
            S_WB_LOAD: ctrl.wb_src = WB_LOAD_EXTRACT;
            S_WB_LINK: begin
                ctrl.alu_src_a = A_INSTR_PC;
                ctrl.alu_src_b = B_FOUR;
                ctrl.wb_src = WB_ALU_LINK;
            end
            S_MDU_START, S_MDU_WAIT: ctrl.mdu_op = decoded.mdu_op;
            S_WB_MDU: ctrl.wb_src = WB_MDU_RESULT;
            default: ;
        endcase

        // Grants are sampled at the end of this phase, before the state changes.
        retire_valid = 1'b0;
        if (rst_n && fault_event == NONE) begin
            case (state)
                S_IF_REQ: begin
                    ctrl.imem_en = 1;
                    ctrl.instr_pc_write = 1;
                    ctrl.pc_write = 1;
                end
                S_IF_CAPTURE: ctrl.ir_write = 1;
                S_ID: begin
                    if (decoded.instr_class == CLASS_FENCE) retire_valid = 1;
                    else ctrl.ab_write = 1;
                end
                S_EX_ALU, S_EX_MEM, S_EX_BRANCH_TARGET, S_EX_UPPER:
                    ctrl.aluout_write = 1;
                S_EX_BRANCH: begin
                    ctrl.pc_write = branch_taken;
                    retire_valid = 1;
                end
                S_EX_JAL, S_EX_JALR: ctrl.pc_write = 1;
                S_MEM_WR: retire_valid = 1;
                S_WB_ALU, S_WB_LOAD, S_WB_LINK, S_WB_MDU: begin
                    ctrl.reg_write = decoded.rd != 0;
                    retire_valid = 1;
                end
                S_MDU_START: ctrl.mdu_start = !mdu_busy;
                S_MDU_WAIT: ctrl.mdu_result_write = mdu_done;
                default: ;
            endcase
        end

        // These strobes also select the combinational LSU address in datapath.
        // Keep them independent of fault_event (which includes EX_MEM alignment).
        // In the two request phases only the saved-address range can veto a grant.
        ctrl.dmem_en = rst_n && data_valid && (state == S_MEM_RD_REQ || state == S_MEM_WR);
        ctrl.dmem_we = rst_n && data_valid && state == S_MEM_WR;
        ctrl.mdr_write = rst_n && state == S_MEM_RD_CAPTURE;
    end
endmodule
