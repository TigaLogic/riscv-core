`timescale 1ns/1ps

// RV32I field extraction and combinational instruction control generation.
module instruction_decoder (
    input  logic [31:0] instr,
    output logic [6:0]  opcode,
    output logic [2:0]  funct3,
    output logic [6:0]  funct7,
    output logic [4:0]  rs1,
    output logic [4:0]  rs2,
    output logic [4:0]  rd,
    output logic [3:0]  alu_op,
    output logic [2:0]  imm_sel,
    output logic [1:0]  alu_src_a,
    output logic        alu_src_b,
    output logic        exec_sel,
    output logic [1:0]  wb_sel,
    output logic [1:0]  next_pc_sel,
    output logic        branch_en,
    output logic        reg_write,
    output logic        mem_read,
    output logic        mem_write,
    output logic        illegal_instr,
    output logic        ecall_req,
    output logic        ebreak_req
);
    import alu_op_pkg::*;
    import imm_sel_pkg::*;
    import decode_ctrl_pkg::*;

    localparam logic [6:0] OPCODE_LUI      = 7'b0110111;
    localparam logic [6:0] OPCODE_AUIPC    = 7'b0010111;
    localparam logic [6:0] OPCODE_JAL      = 7'b1101111;
    localparam logic [6:0] OPCODE_JALR     = 7'b1100111;
    localparam logic [6:0] OPCODE_BRANCH   = 7'b1100011;
    localparam logic [6:0] OPCODE_LOAD     = 7'b0000011;
    localparam logic [6:0] OPCODE_STORE    = 7'b0100011;
    localparam logic [6:0] OPCODE_OP_IMM   = 7'b0010011;
    localparam logic [6:0] OPCODE_OP       = 7'b0110011;
    localparam logic [6:0] OPCODE_MISC_MEM = 7'b0001111;
    localparam logic [6:0] OPCODE_SYSTEM   = 7'b1110011;

    localparam logic [6:0] FUNCT7_BASE = 7'b0000000;
    localparam logic [6:0] FUNCT7_ALT  = 7'b0100000;

    assign opcode = instr[6:0];
    assign rd     = instr[11:7];
    assign funct3 = instr[14:12];
    assign rs1    = instr[19:15];
    assign rs2    = instr[24:20];
    assign funct7 = instr[31:25];

    always_comb begin
        // Safe defaults for unsupported and illegal encodings. The core
        // later qualifies these raw requests with its execution guard.
        alu_op        = ALU_ADD;
        imm_sel       = IMM_NONE;
        alu_src_a     = ALU_SRC_A_RS1;
        alu_src_b     = ALU_SRC_B_RS2;
        exec_sel      = EXEC_ALU;
        wb_sel        = WB_EXEC;
        next_pc_sel   = NEXT_PC_SEQ;
        branch_en     = 1'b0;
        reg_write     = 1'b0;
        mem_read      = 1'b0;
        mem_write     = 1'b0;
        illegal_instr = 1'b1;
        ecall_req     = 1'b0;
        ebreak_req    = 1'b0;

        case (opcode)
            OPCODE_LUI: begin
                illegal_instr = 1'b0;
                imm_sel       = IMM_U;
                alu_src_a     = ALU_SRC_A_ZERO;
                alu_src_b     = ALU_SRC_B_IMM;
                reg_write     = 1'b1;
            end

            OPCODE_AUIPC: begin
                illegal_instr = 1'b0;
                imm_sel       = IMM_U;
                alu_src_a     = ALU_SRC_A_PC;
                alu_src_b     = ALU_SRC_B_IMM;
                reg_write     = 1'b1;
            end

            OPCODE_JAL: begin
                illegal_instr = 1'b0;
                imm_sel       = IMM_J;
                wb_sel        = WB_PC_PLUS4;
                next_pc_sel   = NEXT_PC_JAL;
                reg_write     = 1'b1;
            end

            OPCODE_JALR: begin
                if (funct3 == 3'b000) begin
                    illegal_instr = 1'b0;
                    imm_sel       = IMM_I;
                    alu_src_b     = ALU_SRC_B_IMM;
                    wb_sel        = WB_PC_PLUS4;
                    next_pc_sel   = NEXT_PC_JALR;
                    reg_write     = 1'b1;
                end
            end

            OPCODE_BRANCH: begin
                case (funct3)
                    3'b000, 3'b001, 3'b100, 3'b101, 3'b110, 3'b111: begin
                        illegal_instr = 1'b0;
                        imm_sel       = IMM_B;
                        next_pc_sel   = NEXT_PC_BRANCH;
                        branch_en     = 1'b1;
                    end
                    default: ;
                endcase
            end

            OPCODE_LOAD: begin
                case (funct3)
                    3'b000, 3'b001, 3'b010, 3'b100, 3'b101: begin
                        illegal_instr = 1'b0;
                        imm_sel       = IMM_I;
                        alu_src_b     = ALU_SRC_B_IMM;
                        wb_sel        = WB_LOAD;
                        reg_write     = 1'b1;
                        mem_read      = 1'b1;
                    end
                    default: ;
                endcase
            end

            OPCODE_STORE: begin
                case (funct3)
                    3'b000, 3'b001, 3'b010: begin
                        illegal_instr = 1'b0;
                        imm_sel       = IMM_S;
                        alu_src_b     = ALU_SRC_B_IMM;
                        mem_write     = 1'b1;
                    end
                    default: ;
                endcase
            end

            OPCODE_OP_IMM: begin
                // funct7 is part of the immediate for non-shift operations.
                case (funct3)
                    3'b000: begin alu_op = ALU_ADD;  illegal_instr = 1'b0; end
                    3'b010: begin alu_op = ALU_SLT;  illegal_instr = 1'b0; end
                    3'b011: begin alu_op = ALU_SLTU; illegal_instr = 1'b0; end
                    3'b100: begin alu_op = ALU_XOR;  illegal_instr = 1'b0; end
                    3'b110: begin alu_op = ALU_OR;   illegal_instr = 1'b0; end
                    3'b111: begin alu_op = ALU_AND;  illegal_instr = 1'b0; end
                    3'b001: begin
                        if (funct7 == FUNCT7_BASE) begin
                            alu_op        = ALU_SLL;
                            illegal_instr = 1'b0;
                        end
                    end
                    3'b101: begin
                        case (funct7)
                            FUNCT7_BASE: begin alu_op = ALU_SRL; illegal_instr = 1'b0; end
                            FUNCT7_ALT:  begin alu_op = ALU_SRA; illegal_instr = 1'b0; end
                            default: ;
                        endcase
                    end
                    default: ;
                endcase
                if (!illegal_instr) begin
                    imm_sel   = IMM_I;
                    alu_src_b = ALU_SRC_B_IMM;
                    reg_write = 1'b1;
                end
            end

            OPCODE_OP: begin
                // Only the ten base integer funct7/funct3 pairs are legal.
                // In particular, funct7=0000001 (RV32M) is unsupported here.
                case ({funct7, funct3})
                    {FUNCT7_BASE, 3'b000}: begin alu_op = ALU_ADD;  illegal_instr = 1'b0; end
                    {FUNCT7_ALT,  3'b000}: begin alu_op = ALU_SUB;  illegal_instr = 1'b0; end
                    {FUNCT7_BASE, 3'b001}: begin alu_op = ALU_SLL;  illegal_instr = 1'b0; end
                    {FUNCT7_BASE, 3'b010}: begin alu_op = ALU_SLT;  illegal_instr = 1'b0; end
                    {FUNCT7_BASE, 3'b011}: begin alu_op = ALU_SLTU; illegal_instr = 1'b0; end
                    {FUNCT7_BASE, 3'b100}: begin alu_op = ALU_XOR;  illegal_instr = 1'b0; end
                    {FUNCT7_BASE, 3'b101}: begin alu_op = ALU_SRL;  illegal_instr = 1'b0; end
                    {FUNCT7_ALT,  3'b101}: begin alu_op = ALU_SRA;  illegal_instr = 1'b0; end
                    {FUNCT7_BASE, 3'b110}: begin alu_op = ALU_OR;   illegal_instr = 1'b0; end
                    {FUNCT7_BASE, 3'b111}: begin alu_op = ALU_AND;  illegal_instr = 1'b0; end
                    default: ;
                endcase
                if (!illegal_instr)
                    reg_write = 1'b1;
            end

            OPCODE_MISC_MEM: begin
                // The single-hart, in-order local memory already satisfies
                // FENCE ordering. Base RV32I ignores reserved FENCE fields.
                if (funct3 == 3'b000)
                    illegal_instr = 1'b0;
            end

            OPCODE_SYSTEM: begin
                case (instr)
                    32'h0000_0073: begin illegal_instr = 1'b0; ecall_req  = 1'b1; end
                    32'h0010_0073: begin illegal_instr = 1'b0; ebreak_req = 1'b1; end
                    default: ;
                endcase
            end

            default: ;
        endcase
    end
endmodule
