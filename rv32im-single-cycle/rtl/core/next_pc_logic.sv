`timescale 1ns/1ps

// RV32I next-address selection. PC+4 and JALR's sum come from existing datapaths.
module next_pc_logic (
    input  logic [31:0] pc,
    input  logic [31:0] pc_plus4,
    input  logic [31:0] imm,
    input  logic [31:0] alu_result,
    input  logic [1:0]  next_pc_sel,
    input  logic        branch_taken,
    output logic [31:0] next_pc,
    output logic        target_misaligned
);
    import decode_ctrl_pkg::*;

    logic [31:0] pc_target, jalr_target;
    logic redirect;

    assign pc_target = pc + imm;
    assign jalr_target = {alu_result[31:1], 1'b0};

    always_comb begin
        next_pc = pc_plus4;
        redirect = 1'b0;
        case (next_pc_sel)
            NEXT_PC_BRANCH: begin
                if (branch_taken) begin
                    next_pc = pc_target;
                    redirect = 1'b1;
                end
            end
            NEXT_PC_JAL: begin
                next_pc = pc_target;
                redirect = 1'b1;
            end
            NEXT_PC_JALR: begin
                next_pc = jalr_target;
                redirect = 1'b1;
            end
            default: ;
        endcase
    end

    // A current-PC alignment fault is detected by the external fetch guard.
    // A non-taken branch must not report its unused target as a fault.
    assign target_misaligned = redirect && (|next_pc[1:0]);
endmodule
