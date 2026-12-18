`timescale 1ns/1ps

module next_pc_logic_tb;
    import decode_ctrl_pkg::*;

    logic [31:0] pc, pc_plus4, imm, alu_result;
    logic [1:0] next_pc_sel;
    logic branch_taken;
    wire [31:0] next_pc;
    wire target_misaligned;
    integer checks = 0;

    next_pc_logic dut (.*);

    // Integrated combinational path with the existing decoder, immediate
    // generator and ALU. PC+4 is supplied once as in the full-core datapath.
    logic [31:0] instr, int_pc, rs1_data, rs2_data;
    wire [31:0] int_pc_plus4, int_imm, int_alu_result, int_next_pc;
    wire [31:0] alu_a, alu_b;
    wire [2:0] funct3, imm_sel;
    wire [3:0] alu_op;
    wire [1:0] alu_src_a, int_next_pc_sel, wb_sel;
    wire alu_src_b, branch_en, int_branch_taken, int_target_misaligned;
    wire illegal_instr, reg_write, mem_read, mem_write;

    assign int_pc_plus4 = int_pc + 32'd4;
    assign alu_a = (alu_src_a == ALU_SRC_A_PC) ? int_pc :
                   (alu_src_a == ALU_SRC_A_ZERO) ? 32'b0 : rs1_data;
    assign alu_b = alu_src_b ? int_imm : rs2_data;

    instruction_decoder decoder (
        .instr(instr), .funct3(funct3), .imm_sel(imm_sel), .alu_op(alu_op),
        .alu_src_a(alu_src_a), .alu_src_b(alu_src_b), .next_pc_sel(int_next_pc_sel),
        .branch_en(branch_en), .illegal_instr(illegal_instr), .wb_sel(wb_sel),
        .reg_write(reg_write), .mem_read(mem_read), .mem_write(mem_write)
    );
    immediate_generator immgen (.instr(instr), .imm_sel(imm_sel), .imm(int_imm));
    alu alu_dut (.a(alu_a), .b(alu_b), .alu_op(alu_op), .alu_result(int_alu_result));
    branch_unit branch_dut (
        .rs1_data(rs1_data), .rs2_data(rs2_data), .funct3(funct3),
        .branch_en(branch_en), .branch_taken(int_branch_taken)
    );
    next_pc_logic integrated (
        .pc(int_pc), .pc_plus4(int_pc_plus4), .imm(int_imm),
        .alu_result(int_alu_result), .next_pc_sel(int_next_pc_sel),
        .branch_taken(int_branch_taken), .next_pc(int_next_pc),
        .target_misaligned(int_target_misaligned)
    );

    task automatic check(
        input string label_text,
        input logic [31:0] current_pc, fallthrough, offset, alu_sum,
        input logic [1:0] select,
        input logic taken,
        input logic [31:0] expected,
        input logic expected_fault
    );
        pc = current_pc;
        pc_plus4 = fallthrough;
        imm = offset;
        alu_result = alu_sum;
        next_pc_sel = select;
        branch_taken = taken;
        #1;
        checks = checks + 1;
        if ({next_pc, target_misaligned} !== {expected, expected_fault})
            $fatal(1, "FAIL %0d %s: expected=%h/%b actual=%h/%b",
                   checks, label_text, expected, expected_fault, next_pc, target_misaligned);
        $display("PASS %04d: %s pc=%h pc4=%h imm=%h alu=%h sel=%b taken=%b next=%h fault=%b",
                 checks, label_text, pc, pc_plus4, imm, alu_result, next_pc_sel,
                 branch_taken, next_pc, target_misaligned);
        #1;
    endtask

    function automatic logic [31:0] encode_branch(
        input logic [2:0] op,
        input logic [12:0] offset
    );
        return {offset[12], offset[10:5], 5'd7, 5'd6, op,
                offset[4:1], offset[11], 7'h63};
    endfunction

    function automatic logic [31:0] encode_jal(input logic [20:0] offset);
        return {offset[20], offset[10:1], offset[11], offset[19:12], 5'd5, 7'h6f};
    endfunction

    function automatic logic [31:0] encode_jalr(input logic [11:0] offset);
        return {offset, 5'd6, 3'b000, 5'd5, 7'h67};
    endfunction

    task automatic check_integrated(
        input string label_text,
        input logic [31:0] instruction, current_pc, a, b,
        input logic [31:0] expected_imm, expected_pc,
        input logic [1:0] expected_sel,
        input logic expected_taken, expected_fault, expected_illegal
    );
        instr = instruction;
        int_pc = current_pc;
        rs1_data = a;
        rs2_data = b;
        #1;
        checks = checks + 1;
        if ({int_imm, int_next_pc_sel, int_branch_taken, int_next_pc,
             int_target_misaligned, illegal_instr} !==
            {expected_imm, expected_sel, expected_taken, expected_pc,
             expected_fault, expected_illegal})
            $fatal(1, "FAIL %0d %s: instr=%h imm=%h sel=%b taken=%b next=%h fault=%b illegal=%b",
                   checks, label_text, instr, int_imm, int_next_pc_sel, int_branch_taken,
                   int_next_pc, int_target_misaligned, illegal_instr);
        if (expected_sel == NEXT_PC_JALR && int_alu_result !== (a + expected_imm))
            $fatal(1, "FAIL %0d: JALR ALU sum=%h expected=%h",
                   checks, int_alu_result, a + expected_imm);
        if (expected_sel == NEXT_PC_JAL || expected_sel == NEXT_PC_JALR) begin
            if ({wb_sel, reg_write, mem_read, mem_write} !== {WB_PC_PLUS4, 3'b100})
                $fatal(1, "FAIL %0d: jump write-back controls", checks);
        end
        $display("PASS %04d: %s instr=%h pc=%h a=%h b=%h imm=%h alu=%h sel=%b taken=%b next=%h fault=%b illegal=%b",
                 checks, label_text, instr, int_pc, rs1_data, rs2_data, int_imm, int_alu_result,
                 int_next_pc_sel, int_branch_taken, int_next_pc, int_target_misaligned, illegal_instr);
        #1;
    endtask

    initial begin
        if ($test$plusargs("dump")) begin
            $dumpfile("next_pc_logic_tb.vcd");
            $dumpvars(0, next_pc_logic_tb);
        end

        check("sequential", 'h1000, 'h1004, 2, 'h1003, NEXT_PC_SEQ, 0, 'h1004, 0);
        check("external PC+4 selected", 'h1000, 'h2000, 2, 'h1003, NEXT_PC_SEQ, 1, 'h2000, 0);
        check("sequential wrap", 'hffff_fffc, 0, 2, 3, NEXT_PC_SEQ, 0, 0, 0);
        check("branch not taken unaligned target", 'h1000, 'h1004, 2, 3, NEXT_PC_BRANCH, 0, 'h1004, 0);
        check("branch forward", 'h1000, 'h1004, 12, 0, NEXT_PC_BRANCH, 1, 'h100c, 0);
        check("branch backward", 'h1000, 'h1004, -12, 0, NEXT_PC_BRANCH, 1, 'h0ff4, 0);
        check("branch taken misaligned", 'h1000, 'h1004, 2, 0, NEXT_PC_BRANCH, 1, 'h1002, 1);
        check("branch wraps high", 'hffff_fffc, 0, 8, 0, NEXT_PC_BRANCH, 1, 4, 0);
        check("branch wraps low", 0, 4, -4, 0, NEXT_PC_BRANCH, 1, 'hffff_fffc, 0);
        check("JAL forward", 'h1000, 'h1004, 16, 0, NEXT_PC_JAL, 0, 'h1010, 0);
        check("JAL backward", 'h1000, 'h1004, -16, 0, NEXT_PC_JAL, 1, 'h0ff0, 0);
        check("JAL misaligned", 'h1000, 'h1004, -2, 0, NEXT_PC_JAL, 0, 'h0ffe, 1);
        check("JAL wrap", 'hffff_fffc, 0, 4, 0, NEXT_PC_JAL, 0, 0, 0);
        check("JALR low bits 00", 'h1000, 'h1004, 16, 'h2000, NEXT_PC_JALR, 0, 'h2000, 0);
        check("JALR low bits 01", 'h1000, 'h1004, 16, 'h2001, NEXT_PC_JALR, 0, 'h2000, 0);
        check("JALR low bits 10", 'h1000, 'h1004, 16, 'h2002, NEXT_PC_JALR, 0, 'h2002, 1);
        check("JALR low bits 11", 'h1000, 'h1004, 16, 'h2003, NEXT_PC_JALR, 0, 'h2002, 1);
        check("JALR maximum", 0, 4, 0, 'hffff_ffff, NEXT_PC_JALR, 1, 'hffff_fffe, 1);
        check("JALR zero", 'h1000, 'h1004, 0, 0, NEXT_PC_JALR, 0, 0, 0);
        check("unknown select", 'h1000, 'h1004, 2, 3, 2'bx1, 1, 'h1004, 0);
        check("high impedance select", 'h1000, 'h1004, 2, 3, 2'bz0, 1, 'h1004, 0);
        check("unknown branch condition", 'h1000, 'h1004, 2, 3, NEXT_PC_BRANCH, 1'bx, 'h1004, 0);
        check("recovery taken", 'h1000, 'h1004, 4, 0, NEXT_PC_BRANCH, 1, 'h1004, 0);

        check_integrated("BEQ taken", encode_branch(0, 12), 'h1000, 7, 7, 12, 'h100c, NEXT_PC_BRANCH, 1, 0, 0);
        check_integrated("BEQ untaken misaligned", encode_branch(0, 2), 'h1000, 7, 8, 2, 'h1004, NEXT_PC_BRANCH, 0, 0, 0);
        check_integrated("BNE taken", encode_branch(1, -12), 'h1000, 7, 8, -12, 'h0ff4, NEXT_PC_BRANCH, 1, 0, 0);
        check_integrated("BNE untaken", encode_branch(1, -2), 'h1000, 7, 7, -2, 'h1004, NEXT_PC_BRANCH, 0, 0, 0);
        check_integrated("BLT taken", encode_branch(4, -4096), 'h2000, 'h8000_0000, 'h7fff_ffff, -4096, 'h1000, NEXT_PC_BRANCH, 1, 0, 0);
        check_integrated("BLT untaken", encode_branch(4, 4094), 'h2000, 'h7fff_ffff, 'h8000_0000, 4094, 'h2004, NEXT_PC_BRANCH, 0, 0, 0);
        check_integrated("BGE taken misaligned", encode_branch(5, 4094), 'h2000, 'h7fff_ffff, 'h8000_0000, 4094, 'h2ffe, NEXT_PC_BRANCH, 1, 1, 0);
        check_integrated("BGE untaken", encode_branch(5, 4), 'h1000, 'h8000_0000, 'h7fff_ffff, 4, 'h1004, NEXT_PC_BRANCH, 0, 0, 0);
        check_integrated("BLTU taken", encode_branch(6, 4092), 'h2000, 'h7fff_ffff, 'h8000_0000, 4092, 'h2ffc, NEXT_PC_BRANCH, 1, 0, 0);
        check_integrated("BLTU untaken", encode_branch(6, 2), 'h1000, 'h8000_0000, 'h7fff_ffff, 2, 'h1004, NEXT_PC_BRANCH, 0, 0, 0);
        check_integrated("BGEU taken", encode_branch(7, -4096), 0, 'hffff_ffff, 0, -4096, 'hffff_f000, NEXT_PC_BRANCH, 1, 0, 0);
        check_integrated("BGEU untaken", encode_branch(7, 2), 'h1000, 0, 'hffff_ffff, 2, 'h1004, NEXT_PC_BRANCH, 0, 0, 0);
        check_integrated("JAL positive limit", encode_jal(1048574), 'h1000, 0, 0, 1048574, 'h100ffe, NEXT_PC_JAL, 0, 1, 0);
        check_integrated("JAL aligned positive", encode_jal(1048572), 'h1000, 0, 0, 1048572, 'h100ffc, NEXT_PC_JAL, 0, 0, 0);
        check_integrated("JAL negative limit", encode_jal(-1048576), 'h1000, 0, 0, -1048576, 'hfff01000, NEXT_PC_JAL, 0, 0, 0);
        check_integrated("JAL zero offset", encode_jal(0), 'h1000, 0, 0, 0, 'h1000, NEXT_PC_JAL, 0, 0, 0);
        check_integrated("JALR positive odd", encode_jalr(2047), 'h1000, 'h2001, 0, 2047, 'h2800, NEXT_PC_JALR, 0, 0, 0);
        check_integrated("JALR negative limit", encode_jalr(-2048), 'h1000, 'h2001, 0, -2048, 'h1800, NEXT_PC_JALR, 0, 0, 0);
        check_integrated("JALR misaligned after mask", encode_jalr(-1), 'h1000, 'h2004, 0, -1, 'h2002, NEXT_PC_JALR, 0, 1, 0);
        check_integrated("JALR wrap", encode_jalr(1), 'h1000, 'hffff_ffff, 0, 1, 0, NEXT_PC_JALR, 0, 0, 0);
        check_integrated("reserved branch", encode_branch(2, 2), 'h1000, 7, 7, 0, 'h1004, NEXT_PC_SEQ, 0, 0, 1);
        check_integrated("ordinary ADDI sequential", 32'h00500093, 'hffff_fffc, 0, 0, 5, 0, NEXT_PC_SEQ, 0, 0, 0);

        $display("PASS: all %0d next PC logic checks passed.", checks);
        $finish;
    end
endmodule
