`timescale 1ns/1ps

module control_pkg_tb;
    import control_pkg::*;
    import alu_op_pkg::*;
    import imm_sel_pkg::*;
    import mdu_op_pkg::*;

    logic clk, rst_n;
    wire imem_en, dmem_en, busy, done;
    wire [31:0] imem_addr, imem_rdata, dmem_addr, dmem_wdata, dmem_rdata;
    wire [3:0] dmem_wstrb;
    wire [31:0] pc, instr_pc, instr, alu_result, aluout, a, b, result;
    wire data_misalign, target_misalign, branch_taken, retire_valid;
    wire [31:0] store_data;
    wire [3:0] store_mask;
    fault_t fault_info, system_fault;
    debug_t debug_info, system_debug;
    retire_t retire, system_retire, retire_data;
    decoded_t decoded;
    ctrl_t ctrl;
    state_t state, next_state;
    fault_cause_t fault_event;

    // Elaboration checks only. No CPU behavior is simulated here.
    rv32im_multicycle_core core (
        .clk(clk), .rst_n(rst_n),
        .imem_en(imem_en), .imem_addr(imem_addr), .imem_rdata(imem_rdata),
        .dmem_en(dmem_en), .dmem_addr(dmem_addr), .dmem_wdata(dmem_wdata),
        .dmem_wstrb(dmem_wstrb), .dmem_rdata(dmem_rdata),
        .fault_info(fault_info), .debug_info(debug_info), .retire(retire)
    );
    rv32im_multicycle_system #(.ENABLE_M(1'b1)) system_m (
        .clk(clk), .rst_n(rst_n), .fault_info(system_fault),
        .debug_info(system_debug), .retire(system_retire)
    );
    synchronous_instruction_memory imem (
        .clk(clk), .en(imem_en), .word_addr(imem_addr[14:2]), .rdata(imem_rdata)
    );
    synchronous_data_memory dmem (
        .clk(clk), .en(dmem_en), .word_addr(dmem_addr[14:2]),
        .wdata(dmem_wdata), .wstrb(dmem_wstrb), .rdata(dmem_rdata)
    );
    multicycle_decoder decoder (.instr(instr), .decoded(decoded));
    control_unit controller (
        .clk(clk), .rst_n(rst_n), .decoded(decoded),
        .fetch_valid(1'b1), .data_valid(1'b1), .data_misalign(data_misalign),
        .target_misalign(target_misalign), .branch_taken(branch_taken),
        .mdu_busy(busy), .mdu_done(done), .state(state), .next_state(next_state),
        .ctrl(ctrl), .retire_valid(retire_valid), .fault_event(fault_event)
    );
    datapath dp (
        .clk(clk), .rst_n(rst_n), .ctrl(ctrl), .decoded(decoded),
        .imem_rdata(imem_rdata), .dmem_rdata(dmem_rdata), .mdu_result(result),
        .pc(pc), .instr_pc(instr_pc), .instr(instr), .alu_result(alu_result),
        .aluout(aluout), .a(a), .b(b), .dmem_wdata(store_data), .dmem_wstrb(store_mask),
        .data_misalign(data_misalign), .target_misalign(target_misalign),
        .branch_taken(branch_taken), .retire_data(retire_data)
    );
    multicycle_mdu mdu (
        .clk(clk), .rst_n(rst_n), .start(ctrl.mdu_start), .op(ctrl.mdu_op),
        .a(a), .b(b), .busy(busy), .done(done), .result(result)
    );

    retire_t sample;
    ctrl_t controls;
    decoded_t instruction;
    initial begin
        if (core.RESET_PC !== 0 || core.IMEM_BASE !== 0 || core.DMEM_BASE !== 32'h10000 ||
            core.IMEM_ADDR_WIDTH != 13 || core.DMEM_ADDR_WIDTH != 13 ||
            core.ENABLE_M || core.ENABLE_BENCH_MMIO || !system_m.ENABLE_M ||
            system_m.IMEM_BASE !== core.IMEM_BASE || system_m.DMEM_BASE !== core.DMEM_BASE ||
            system_m.IMEM_ADDR_WIDTH != imem.AW || system_m.DMEM_ADDR_WIDTH != dmem.AW)
            $fatal(1, "Configuration mismatch");

        if ($bits(state) != 5 || $bits(decoded) != 33 || $bits(ctrl) != 27 ||
            $bits(fault_info) != 102 || $bits(debug_info) != 101 || $bits(retire) != 303)
            $fatal(1, "Packed interface width mismatch");

        if ($bits(core.imem_addr) != 32 || $bits(core.dmem_addr) != 32 ||
            $bits(core.dmem_wstrb) != 4 || $bits(imem.word_addr) != 13 ||
            $bits(dmem.word_addr) != 13 || $bits(mdu.op) != 3 ||
            $bits(mdu.result) != 32 || $bits(sample.retire_order) != 64 ||
            $bits(sample.retire_rd_addr) != 5 || $bits(sample.retire_mem_rmask) != 4 ||
            $bits(sample.retire_mem_wstrb) != 4)
            $fatal(1, "Port or retirement field width mismatch");

        controls = '0;
        instruction = '0;
        instruction.alu_op = ALU_SRA;
        instruction.imm_sel = IMM_J;
        instruction.mdu_op = MDU_REMU;
        controls.alu_op = instruction.alu_op;
        controls.mdu_op = instruction.mdu_op;
        controls.alu_src_a = A_INSTR_PC;
        controls.alu_src_b = B_FOUR;
        controls.pc_src = PC_JALR_ALIGNED;
        controls.wb_src = WB_MDU_RESULT;
        if (controls !== {12'b0, 2'd1, 2'd2, 4'hd, 2'd2, 2'd3, 3'd7} ||
            instruction.imm_sel !== 3'd5)
            $fatal(1, "Control field positions or mux encoding mismatch");

        if ({S_IF_REQ, S_IF_CAPTURE, S_ID, S_EX_ALU, S_EX_MEM, S_EX_BRANCH_TARGET,
             S_EX_BRANCH, S_EX_JAL, S_EX_JALR, S_EX_UPPER, S_MEM_RD_REQ,
             S_MEM_RD_CAPTURE, S_MEM_WR, S_WB_ALU, S_WB_LOAD, S_WB_LINK,
             S_WB_MDU, S_MDU_START, S_MDU_WAIT, S_FAULT} !==
            {5'd0,5'd1,5'd2,5'd3,5'd4,5'd5,5'd6,5'd7,5'd8,5'd9,
             5'd10,5'd11,5'd12,5'd13,5'd14,5'd15,5'd16,5'd17,5'd18,5'd19})
            $fatal(1, "Debug state order mismatch");

        if ({NONE, ILLEGAL_INSTR, INSTR_ACCESS, INSTR_MISALIGNED, LOAD_ACCESS,
             LOAD_MISALIGNED, STORE_ACCESS, STORE_MISALIGNED, ECALL, EBREAK,
             INTERNAL_STATE} !== 44'h0123456789a)
            $fatal(1, "Fault cause encoding mismatch");

        if ({ALU_ADD, ALU_SUB, ALU_SLL, ALU_SLT, ALU_SLTU, ALU_XOR,
             ALU_SRL, ALU_SRA, ALU_OR, ALU_AND} !== 40'h0812345d67 ||
            {IMM_NONE, IMM_I, IMM_S, IMM_B, IMM_U, IMM_J} !== 18'o012345 ||
            {MDU_MUL, MDU_MULH, MDU_MULHSU, MDU_MULHU,
             MDU_DIV, MDU_DIVU, MDU_REM, MDU_REMU} !== 24'o01234567)
            $fatal(1, "Lab 01 operation encoding mismatch");

        sample = '0;
        sample.retire_valid = 1'b1;
        sample.retire_order = 64'h8000_0000_0000_0001;
        sample.retire_mem_wstrb = 4'b1000;
        sample.retire_mem_wdata = 32'hab00_0000;
        if (sample !== {1'b1, 64'h8000_0000_0000_0001, 170'b0, 4'b1000,
                        32'b0, 32'hab00_0000})
            $fatal(1, "Retirement field positions mismatch");
        $display("PASS: control_pkg contract checks");
        $finish;
    end
endmodule
