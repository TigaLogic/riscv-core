// Sample in the active region. Unreset datapath registers may be unknown
// before their first capture. Even then an unauthorized change is an error.
integer hits [0:399];
integer last_phase, waits;
integer next_sample;
logic [31:0] expected_reg, expected_pc;
logic [4:0] written_rd;
logic wrote_reg;
logic [31:0] old_ir, old_alu, old_result, old_read;
logic allow_ir, allow_alu, allow_result;
logic [31:0] saved_addr;
wire [4:0] phase_id = debug_info.debug_state;
wire store = dut.dmem_en && |dut.dmem_wstrb;
wire [31:0] ir = dut.core.instr;

task automatic quiet;
    if ({dut.imem_en,dut.dmem_en,dut.dmem_wstrb,retire.retire_valid,
         retire.retire_rd_we,dut.core.ctrl.reg_write,dut.core.ctrl.pc_write,
         dut.core.ctrl.mdu_start,dut.core.ctrl.ir_write,dut.core.ctrl.aluout_write,
         dut.core.ctrl.mdu_result_write,dut.core.ctrl.ab_write,dut.core.ctrl.mdr_write,
         dut.core.ctrl.instr_pc_write,dut.core.ctrl.dmem_we} !== 0)
        $fatal(1,"case %0d state %d reset/fault side effect",id,phase_id);
endtask

task automatic monitor;
    integer state_index;
    begin
        if (^{phase_id,dut.core.ctrl,retire.retire_valid,dut.core.mdu_busy,
              dut.core.mdu_done,fault_info.fault,dut.core.pc,dut.core.fault_event} === 1'bx ||
            phase_id > S_FAULT)
            $fatal(1,"case %0d cycle %0d unknown control or invalid state",id,cycles);
        if (last_phase >= 0) begin
            if (phase_id !== next_sample || dut.core.pc !== expected_pc ||
                (wrote_reg && dut.core.dp.rf.regs[written_rd] !== expected_reg))
                $fatal(1,"case %0d state, pc or register update %0d -> %0d",id,last_phase,phase_id);
            state_index = last_phase * 20 + phase_id;
            hits[state_index]++;
            if ((!allow_ir && ir !== old_ir) ||
                (!allow_alu && dut.core.aluout !== old_alu) ||
                (!allow_result && dut.core.dp.mdu_result_q !== old_result))
                $fatal(1,"case %0d early datapath change %0d -> %0d",id,last_phase,phase_id);
            if (dut.dmem_rdata !== old_read)
                $fatal(1,"case %0d DMEM read-first or hold failure",id);
        end
        // Compare the edge grants to what the registers actually captured.
        next_sample = dut.core.next_state;
        expected_pc = dut.core.ctrl.pc_write ? dut.core.dp.next_pc : dut.core.pc;
        wrote_reg = retire.retire_rd_we;
        written_rd = retire.retire_rd_addr;
        expected_reg = retire.retire_rd_data;
        last_phase = phase_id;
        old_ir = ir;
        old_alu = dut.core.aluout;
        old_result = dut.core.dp.mdu_result_q;
        allow_ir = dut.core.ctrl.ir_write;
        allow_alu = dut.core.ctrl.aluout_write;
        allow_result = dut.core.ctrl.mdu_result_write;
        old_read = dut.dmem_en ? dut.dmem.mem[dut.dmem_offset[14:2]] : dut.dmem_rdata;
        if (dut.core.fault_event != NONE || fault_info.fault) quiet();
        if (dut.core.ctrl.ir_write !== (phase_id == S_IF_CAPTURE) ||
            dut.core.ctrl.aluout_write !== (dut.core.fault_event == NONE &&
                (phase_id == S_EX_ALU || phase_id == S_EX_MEM ||
                 phase_id == S_EX_BRANCH_TARGET || phase_id == S_EX_UPPER)) ||
            dut.core.ctrl.mdu_result_write !== (phase_id == S_MDU_WAIT && dut.core.mdu_done) ||
            dut.core.ctrl.mdu_start !== (phase_id == S_MDU_START && !dut.core.mdu_busy) ||
            dut.core.ctrl.ab_write !== (phase_id == S_ID && dut.core.fault_event == NONE && !retire.retire_valid) ||
            dut.core.ctrl.mdr_write !== (phase_id == S_MEM_RD_CAPTURE))
            $fatal(1,"case %0d invalid capture grant state %0d",id,phase_id);
        if (phase_id == S_IF_CAPTURE && ^dut.imem_rdata === 1'bx)
            $fatal(1,"case %0d unknown fetch data",id);
        if (phase_id == S_MDU_START) begin
            if (dut.core.mdu_busy || ^{dut.core.a,dut.core.b} === 1'bx)
                $fatal(1,"case %0d invalid M request",id);
            waits = 0;
        end
        if (phase_id == S_MDU_WAIT) begin
            waits++;
            if (waits > 34 || dut.core.mdu_busy !== !dut.core.mdu_done ||
                (dut.core.mdu_done && ^dut.core.mdu_result === 1'bx))
                $fatal(1,"case %0d M handshake or timeout",id);
        end else if (dut.core.mdu_done || dut.core.mdu_busy)
            $fatal(1,"case %0d stray M activity",id);
        if (retire.retire_order !== order_count || dut.core.dp.rf_we !== retire.retire_rd_we ||
            dut.core.ctrl.reg_write !== retire.retire_rd_we ||
            (retire.retire_rd_we && (!retire.retire_valid || retire.retire_rd_addr == 0)) ||
            (dut.core.decoded.rs1 == 0 && dut.core.dp.rs1_data !== 0) ||
            (dut.core.decoded.rs2 == 0 && dut.core.dp.rs2_data !== 0))
            $fatal(1,"case %0d retirement or x0 violation",id);
        if (dut.imem_en !== (phase_id == S_IF_REQ && dut.core.fault_event == NONE) ||
            dut.dmem_en !== (phase_id == S_MEM_RD_REQ || phase_id == S_MEM_WR) ||
            store !== (phase_id == S_MEM_WR && retire.retire_valid) ||
            dut.dmem_wstrb !== retire.retire_mem_wstrb ||
            ((|dut.dmem_wstrb) && phase_id != S_MEM_WR) ||
            (dut.imem_en && ^dut.imem_addr === 1'bx) ||
            (dut.dmem_en && (dut.dmem_addr < DMEM_BASE || dut.dmem_addr >= DMEM_BASE + 32768 ||
                             ^dut.dmem_addr === 1'bx)) ||
            (dut.imem_en && (dut.imem_addr >= 32768 || dut.imem_addr[1:0] != 0)))
            $fatal(1,"case %0d memory guard",id);
        if (phase_id == S_MEM_RD_REQ) begin
            if (pending) $fatal(1,"duplicate read");
            pending = 1;
            saved_addr = dut.dmem_addr;
        end
        if (retire.retire_valid) begin
            if (^{retire.retire_pc,retire.retire_instr,retire.retire_next_pc,
                retire.retire_rd_we,retire.retire_rd_addr,retire.retire_rd_data,
                retire.retire_mem_rmask,retire.retire_mem_wstrb} === 1'bx ||
                pending !== (|retire.retire_mem_rmask) ||
                (pending && saved_addr !== retire.retire_mem_addr) ||
                (store && {dut.dmem_addr,dut.dmem_wdata} !==
                    {retire.retire_mem_addr,retire.retire_mem_wdata}))
                $fatal(1,"case %0d invalid retirement bus",id);
            pending = 0;
        end
    end
endtask
