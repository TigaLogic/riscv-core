`timescale 1ns/1ps

// Directed control words only. No fetch loop, dispatcher or fault FSM.
module datapath_tb;
    import control_pkg::*;
    import alu_op_pkg::*;

    localparam logic [31:0] START = 32'hffff_fffc;
    logic clk = 0;
    logic rst_n = 0;
    ctrl_t ctrl;
    decoded_t decoded;
    retire_t retire_data;
    logic [31:0] injected, mdu_result;
    logic use_rom = 0, override_read = 0;
    wire [31:0] rom_word, ram_word;
    wire [31:0] imem_rdata = use_rom ? rom_word : injected;
    wire [31:0] dmem_rdata = override_read ? 32'hdeaf_affe : ram_word;
    wire [31:0] pc, instr_pc, instr, alu_result, aluout, a, b, dmem_wdata;
    wire [3:0] dmem_wstrb;
    wire data_misalign, target_misalign, branch_taken;
    integer cycles = 0;
    integer branches = 0;
    integer loads = 0;

    always #5 clk = ~clk;
    multicycle_decoder #(.ENABLE_M(1)) decoder (.instr(instr), .decoded(decoded));
    datapath #(.RESET_PC(START)) dut (.*);
    synchronous_instruction_memory #(.AW(2), .INIT_FILE("memory_small.hex")) rom (
        .clk(clk), .en(ctrl.imem_en), .word_addr(pc[3:2]), .rdata(rom_word)
    );
    synchronous_data_memory #(.INIT_FILE("memory_edges.hex")) ram (
        .clk(clk), .en(rst_n && ctrl.dmem_en), .word_addr(aluout[14:2]),
        .wdata(dmem_wdata), .wstrb(dmem_wstrb), .rdata(ram_word)
    );

    // Drive between active edges. Compare every disabled register against its
    // pre-edge value, including X until a directed case initializes the field.
    task automatic tick;
        logic [31:0] old_pc, old_instr_pc, old_ir, old_a, old_b, old_out;
        logic [31:0] old_mdr, old_mdu;
        begin
            #1;
            old_pc = pc;
            old_instr_pc = instr_pc;
            old_ir = instr;
            old_a = a;
            old_b = b;
            old_out = aluout;
            old_mdr = dut.mdr;
            old_mdu = dut.mdu_result_q;
            @(posedge clk);
            #1;
            cycles++;
            if (!rst_n && pc !== START) $fatal(1, "PC reset");
            if (rst_n && !ctrl.pc_write && pc !== old_pc) $fatal(1, "PC hold");
            if (instr_pc !== ((rst_n && ctrl.instr_pc_write) ? old_pc : old_instr_pc))
                $fatal(1, "InstrPC capture/hold");
            if ((!rst_n || !ctrl.ir_write) && instr !== old_ir) $fatal(1, "IR hold");
            if ((!rst_n || !ctrl.ab_write) && {a,b} !== {old_a,old_b}) $fatal(1, "AB hold");
            if ((!rst_n || !ctrl.aluout_write) && aluout !== old_out) $fatal(1, "ALUOut hold");
            if ((!rst_n || !ctrl.mdr_write) && dut.mdr !== old_mdr) $fatal(1, "MDR hold");
            if ((!rst_n || !ctrl.mdu_result_write) && dut.mdu_result_q !== old_mdu)
                $fatal(1, "MDUResult hold");
            ctrl = '0;
        end
    endtask

    task automatic fetch(input logic [31:0] word);
        logic [31:0] origin, old_ir;
        begin
            origin = pc;
            old_ir = instr;
            injected = word;
            ctrl.imem_en = 1;
            ctrl.pc_write = 1;
            ctrl.instr_pc_write = 1;
            ctrl.alu_src_a = A_PC;
            ctrl.alu_src_b = B_FOUR;
            ctrl.alu_op = ALU_ADD;
            ctrl.pc_src = PC_ALU;
            tick();
            if (pc !== origin + 32'd4 || instr_pc !== origin || instr !== old_ir)
                $fatal(1, "Old PC, early increment or premature IR capture");
            ctrl.ir_write = 1;
            tick();
            injected = ~word;
            if (instr !== word) $fatal(1, "IR capture got %h expected %h", instr, word);
            ctrl.ab_write = 1;
            tick();
            if (!decoded.legal || instr !== word || instr_pc !== origin)
                $fatal(1, "Decode/capture error %h", word);
        end
    endtask

    task automatic writeback(input wb_src_t source, input logic [31:0] expected);
        begin
            ctrl.wb_src = source;
            ctrl.reg_write = 1;
            #1;
            if (retire_data.retire_rd_we !== (instr[11:7] != 0) ||
                retire_data.retire_rd_addr !== instr[11:7] ||
                retire_data.retire_rd_data !== expected ||
                retire_data.retire_pc !== instr_pc || retire_data.retire_instr !== instr ||
                retire_data.retire_next_pc !== pc ||
                {retire_data.retire_valid,retire_data.retire_order} !== 65'b0)
                $fatal(1, "WB instr=%h rd=%d expected=%h got=%h", instr,
                       instr[11:7], expected, retire_data.retire_rd_data);
            tick();
        end
    endtask

    task automatic compute(input alu_src_a_t src_a, input alu_src_b_t src_b,
                           input logic [31:0] expected);
        begin
            ctrl.alu_src_a = src_a;
            ctrl.alu_src_b = src_b;
            ctrl.alu_op = decoded.alu_op;
            ctrl.aluout_write = 1;
            tick();
            if (aluout !== expected) $fatal(1, "ALUOut=%h expected=%h", aluout, expected);
            writeback(WB_ALUOUT, instr[11:7] == 0 ? 32'b0 : expected);
        end
    endtask

    task automatic branch(input logic [2:0] f, input logic [4:0] lhs, rhs,
                          input bit take, input logic [4:0] offset);
        logic [31:0] origin, target;
        begin
            origin = pc;
            target = origin + offset;
            fetch({7'd0, rhs, lhs, f, offset, 7'h63});
            ctrl.alu_src_a = A_INSTR_PC;
            ctrl.alu_src_b = B_IMM;
            ctrl.alu_op = ALU_ADD;
            ctrl.aluout_write = 1;
            tick();
            if (aluout !== target) $fatal(1, "Branch target");
            ctrl.alu_src_a = A_REG;
            ctrl.alu_src_b = B_REG;
            ctrl.alu_op = decoded.alu_op;
            ctrl.pc_src = PC_ALUOUT;
            #1;
            if (branch_taken !== take || target_misalign !== offset[1])
                $fatal(1, "Branch funct3=%b taken=%b bad=%b", f, branch_taken,target_misalign);
            ctrl.pc_write = take && !offset[1];
            #1;
            if (retire_data.retire_next_pc !== (ctrl.pc_write ? target : origin + 4))
                $fatal(1, "Branch next PC before commit");
            tick();
            if (pc !== (take && !offset[1] ? target : origin + 4))
                $fatal(1, "Branch PC");
            branches++;
        end
    endtask

    task automatic effective(input logic [31:0] address, input bit bad);
        begin
            ctrl.alu_src_a = A_REG;
            ctrl.alu_src_b = B_IMM;
            ctrl.alu_op = ALU_ADD;
            #1;
            if (alu_result !== address || data_misalign !== bad || dmem_wstrb !== 0)
                $fatal(1, "Address check got=%h expected=%h misalign=%b", alu_result,address,data_misalign);
            ctrl.aluout_write = !bad;
            tick();
            if (!bad && aluout !== address) $fatal(1, "Wrong latched address");
        end
    endtask

    task automatic load(input logic [2:0] f, input logic [11:0] offset,
                        input logic [3:0] mask, input logic [31:0] expected);
        begin
            fetch({offset,5'd0,f,5'd9,7'h03});
            effective(offset, 0);
            ctrl.dmem_en = 1;
            ctrl.alu_src_b = B_FOUR;
            #1;
            if (dmem_wstrb !== 0 || retire_data.retire_mem_rmask !== 0)
                $fatal(1, "Premature load mask");
            tick();
            if (ram_word !== 32'h80ff_7f01) $fatal(1, "Unexpected raw word %h",ram_word);
            ctrl.mdr_write = 1;
            tick();
            override_read = 1;
            ctrl.wb_src = WB_LOAD_EXTRACT;
            #1;
            if (retire_data.retire_mem_rdata !== 32'h80ff_7f01 ||
                retire_data.retire_mem_addr !== {20'b0,offset} ||
                retire_data.retire_mem_rmask !== mask || retire_data.retire_mem_wstrb !== 0)
                $fatal(1, "Raw MDR or retiring lane error offset=%h", offset);
            writeback(WB_LOAD_EXTRACT, expected);
            override_read = 0;
            loads++;
        end
    endtask

    initial begin
        logic [31:0] origin;
        ctrl = '0;
        injected = '0;
        mdu_result = '0;
        tick();
        rst_n = 1;
        use_rom = 1;
        fetch(32'h00100073); // Last word of the AW=2 ROM. PC wraps to zero.
        if (pc !== 0 || instr_pc !== START) $fatal(1, "PC rollover");
        fetch(32'h00000013);
        use_rom = 0;

        fetch(32'h800000b7); // LUI x1,0x80000
        compute(A_ZERO, B_IMM, 32'h80000000);
        fetch(32'h00100113); // ADDI x2,x0,1
        compute(A_REG, B_IMM, 1);
        fetch(32'h002081b3); // ADD x3,x1,x2
        if (a !== 32'h80000000 || b !== 1) $fatal(1, "RF readback");
        compute(A_REG, B_REG, 32'h80000001);
        fetch(32'hfff18213); // ADDI x4,x3,-1
        if (a !== 32'h80000001) $fatal(1, "dependent read");
        compute(A_REG, B_IMM, 32'h80000000);
        fetch(32'hfff00013); // ADDI x0,x0,-1
        compute(A_REG, B_IMM, 32'hffffffff);
        origin = pc;
        fetch(32'h00001297); // AUIPC x5,1
        compute(A_INSTR_PC, B_IMM, origin + 4096);

        // INT_MIN - 1 wraps positive. Signed and unsigned order differ.
        for (integer f = 0; f < 8; f++) begin
            case (f)
                0, 1: begin
                    branch(f[2:0], 2, 2, f == 0, 8);
                    branch(f[2:0], 1, 2, f == 1, 8);
                end
                4, 5, 6, 7: begin
                    branch(f[2:0], 1, 2, f == 4 || f == 7, 8);
                    branch(f[2:0], 2, 1, f == 5 || f == 6, 8);
                end
                default: ;
            endcase
        end
        branch(0, 1, 2, 0, 2);
        branch(1, 1, 2, 1, 2);

        origin = pc;
        fetch(32'hffdff2ef); // JAL x5,-4
        ctrl.alu_src_a = A_INSTR_PC;
        ctrl.alu_src_b = B_IMM;
        ctrl.pc_write = 1;
        #1;
        if (target_misalign !== 0 || retire_data.retire_next_pc !== origin - 4)
            $fatal(1, "JAL target");
        tick();
        if (pc !== origin - 4) $fatal(1, "JAL PC");
        ctrl.alu_src_a = A_INSTR_PC;
        ctrl.alu_src_b = B_FOUR;
        writeback(WB_ALU_LINK, origin + 4);

        fetch(32'h00210367); // JALR x6,2(x2): 3 becomes 2 and must fault
        ctrl.alu_src_a = A_REG;
        ctrl.alu_src_b = B_IMM;
        ctrl.pc_src = PC_JALR_ALIGNED;
        #1;
        if (alu_result !== 3 || target_misalign !== 1) $fatal(1, "JALR alignment");
        tick();
        origin = pc;
        fetch(32'h00010167); // JALR x2,0(x2), rd == rs1
        ctrl.alu_src_a = A_REG;
        ctrl.alu_src_b = B_IMM;
        ctrl.pc_src = PC_JALR_ALIGNED;
        ctrl.pc_write = 1;
        #1;
        if (target_misalign !== 0 || retire_data.retire_next_pc !== 0)
            $fatal(1, "JALR bit zero");
        tick();
        ctrl.alu_src_a = A_INSTR_PC;
        ctrl.alu_src_b = B_FOUR;
        writeback(WB_ALU_LINK, origin + 4);

        fetch(32'h00010313); // ADDI x6,x2,0 reads the JALR link
        if (a !== origin + 4) $fatal(1, "JALR link was not written to rs1");

        // A misaligned target must be visible before the controller grants a write.
        fetch(32'h0020006f); // JAL x0,+2
        ctrl.alu_src_a = A_INSTR_PC;
        ctrl.alu_src_b = B_IMM;
        ctrl.pc_src = PC_ALU;
        #1;
        if (target_misalign !== 1 || retire_data.retire_next_pc !== pc)
            $fatal(1, "Misaligned JAL target or unexpected PC mutation");
        tick();

        // A fake completion drives the reserved M result port for one edge.
        fetch(32'h023081b3); // MUL x3,x1,x3
        if (a !== 32'h80000000 || b !== 32'h80000001) $fatal(1, "M operands");
        ctrl.mdu_start = 1;
        tick();
        mdu_result = 32'h80ff7f01;
        ctrl.mdu_result_write = 1;
        tick();
        mdu_result = 32'hfeedface;
        repeat (3) tick();
        writeback(WB_MDU_RESULT, 32'h80ff7f01);

        fetch(32'h00302023); // SW x3,0(x0)
        if (b !== 32'h80ff7f01 || a !== 0) $fatal(1, "Stored M result or x0");
        effective(0, 0);
        ctrl.dmem_we = 1;
        #1;
        if (dmem_wstrb !== 0) $fatal(1, "Missing write permission");
        ctrl.dmem_en = 1;
        ctrl.alu_src_b = B_FOUR;
        #1;
        if (dmem_wstrb !== 15 || dmem_wdata !== b ||
            retire_data.retire_mem_addr !== 0 || retire_data.retire_mem_wstrb !== 15 ||
            retire_data.retire_mem_wdata !== b) $fatal(1, "Store payload");
        tick();
        load(0, 2, 4'h4, 32'hffffffff);
        load(4, 3, 4'h8, 32'h00000080);
        load(1, 2, 4'hc, 32'hffff80ff);
        load(5, 0, 4'h3, 32'h00007f01);
        load(2, 0, 4'hf, 32'h80ff7f01);
        load(5, 2, 4'hc, 32'h000080ff);
        load(0, 3, 4'h8, 32'hffffff80);
        load(0, 0, 4'h1, 32'h00000001);

        fetch(32'h00102083); // LW x1,1(x0) over stale, aligned ALUOut
        effective(1, 1);
        fetch(32'h003011a3); // SH x3,3(x0)
        effective(3, 1);
        fetch(32'h003001a3); // SB x3,3(x0)
        effective(3, 0);
        ctrl.dmem_en = 1;
        ctrl.dmem_we = 1;
        #1;
        if (dmem_wstrb !== 8 || dmem_wdata !== 32'h01000000 ||
            retire_data.retire_mem_addr !== 3) $fatal(1, "Store lane 3");
        rst_n = 0;
        #1;
        if (pc === START || dmem_wstrb !== 0 || retire_data.retire_rd_we !== 0)
            $fatal(1, "Reset must gate effects before synchronous PC reset");
        tick();
        rst_n = 1;
        load(2, 0, 15, 32'h80ff7f01);
        fetch(32'h009004b3); // ADD x9,x0,x9
        if (a !== 0 || b !== 32'h80ff7f01) $fatal(1, "Load writeback");
        ctrl.reg_write = 1;
        // Use a known 4 distinct from x9 to catch a leaked RF write.
        ctrl.alu_src_a = A_ZERO;
        ctrl.alu_src_b = B_FOUR;
        ctrl.alu_op = ALU_ADD;
        ctrl.wb_src = WB_ALU_LINK;
        ctrl.ir_write = 1;
        ctrl.ab_write = 1;
        ctrl.aluout_write = 1;
        ctrl.mdr_write = 1;
        ctrl.mdu_result_write = 1;
        ctrl.instr_pc_write = 1;
        ctrl.pc_write = 1;
        rst_n = 0;
        #1;
        if (retire_data.retire_rd_we !== 0) $fatal(1, "RF write during reset");
        tick();
        rst_n = 1;
        fetch(32'h009004b3);
        if (b !== 32'h80ff7f01) $fatal(1, "Reset corrupted register");
        fetch(32'h00301123); // SH x3,2(x0), using the upper half
        effective(2, 0);
        ctrl.dmem_en = 1;
        ctrl.dmem_we = 1;
        #1;
        if (dmem_wstrb !== 12 || dmem_wdata !== 32'h7f010000 ||
            retire_data.retire_mem_addr !== 2 || retire_data.retire_mem_wstrb !== 12)
            $fatal(1, "SH upper lane");
        tick();
        fetch(32'h00002503); // LW x10,0(x0): confirm merged memory after SH
        effective(0, 0);
        ctrl.dmem_en = 1;
        tick();
        ctrl.mdr_write = 1;
        tick();
        override_read = 1;
        writeback(WB_LOAD_EXTRACT, 32'h7f017f01);

        fetch(32'h00050593); // ADDI x11,x10,0
        if (a !== 32'h7f017f01) $fatal(1, "Merged word RF readback");
        if (loads != 9 || branches != 14) $fatal(1, "Incomplete coverage");
        $display("Checked %0d edges, %0d branches and %0d directed loads", cycles, branches, loads);
        $display("PASS: datapath control and capture checks");
        $finish;
    end
endmodule
