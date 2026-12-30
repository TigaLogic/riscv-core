`timescale 1ns/1ps

module rv32im_system_top_tb;
    import core_status_pkg::*;
    import decode_ctrl_pkg::*;
    import mdu_op_pkg::*;

    localparam integer NUM_SCENARIOS = 20;
    localparam integer DMEM_DEPTH = 256;
    localparam logic [31:0] DMEM_BASE = 32'h0000_1000;

    logic [NUM_SCENARIOS-1:0] clk = '0;
    logic [NUM_SCENARIOS-1:0] rst = '1;
    wire [NUM_SCENARIOS-1:0] halted, fault, commit_valid, commit_reg_write;
    wire [NUM_SCENARIOS-1:0] rf_we, pc_en, dmem_ren, dmem_wen, exec_sel;
    wire [2:0] mdu_op [0:NUM_SCENARIOS-1];
    wire [31:0] alu_result [0:NUM_SCENARIOS-1], mdu_result [0:NUM_SCENARIOS-1];
    wire [31:0] exec_result [0:NUM_SCENARIOS-1], lsu_alu_result [0:NUM_SCENARIOS-1];
    wire [31:0] jalr_alu_result [0:NUM_SCENARIOS-1];
    wire [31:0] debug_pc [0:NUM_SCENARIOS-1];
    wire [3:0] stop_reason [0:NUM_SCENARIOS-1];
    wire [31:0] commit_pc [0:NUM_SCENARIOS-1], commit_instr [0:NUM_SCENARIOS-1];
    wire [31:0] commit_next_pc [0:NUM_SCENARIOS-1], commit_wdata [0:NUM_SCENARIOS-1];
    wire [4:0] commit_rd [0:NUM_SCENARIOS-1];
    wire [31:0] imem_rdata [0:NUM_SCENARIOS-1];
    wire [31:0] dmem_addr [0:NUM_SCENARIOS-1], dmem_wdata [0:NUM_SCENARIOS-1];
    wire [3:0] dmem_wstrb [0:NUM_SCENARIOS-1], reason_now [0:NUM_SCENARIOS-1];
    wire [31:0] rf_state [0:NUM_SCENARIOS-1][0:31];
    wire [31:0] mem_state [0:NUM_SCENARIOS-1][0:DMEM_DEPTH-1];

    logic [31:0] previous_rf [0:31], previous_mem [0:DMEM_DEPTH-1];
    logic [133:0] previous_trace;
    integer checks = 0;
    integer traced_commits = 0;
    integer mdu_commits = 0;

    function automatic logic [31:0] reset_vector(input integer id);
        case (id)
            0:  return 32'h000;
            1:  return 32'h200;
            2:  return 32'h220;
            3:  return 32'h240;
            4:  return 32'h260;
            5:  return 32'h202;
            6:  return 32'h280;
            7:  return 32'h2a0;
            8:  return 32'h2c0;
            9:  return 32'h2e0;
            10: return 32'h300;
            11: return 32'h320;
            12: return 32'h340;
            13: return 32'h360;
            14: return 32'h380;
            15: return 32'h3a0;
            16: return 32'h3c0;
            17: return 32'h3e0;
            18: return 32'h3ec;
            19: return 32'h400;
            default: return 'x;
        endcase
    endfunction

    for (genvar id = 0; id < NUM_SCENARIOS; id = id + 1) begin : systems
        rv32im_system_top #(
            .RESET_VECTOR(reset_vector(id)), .IMEM_INIT_FILE("verification/programs/rv32im_core_test.hex"),
            .DMEM_BASE_ADDR(DMEM_BASE), .DMEM_DEPTH_WORDS(DMEM_DEPTH)
        ) dut (
            .clk(clk[id]), .rst(rst[id]), .halted(halted[id]), .fault(fault[id]),
            .stop_reason(stop_reason[id]), .debug_pc(debug_pc[id]),
            .commit_valid(commit_valid[id]), .commit_pc(commit_pc[id]),
            .commit_instr(commit_instr[id]), .commit_next_pc(commit_next_pc[id]),
            .commit_reg_write(commit_reg_write[id]), .commit_rd(commit_rd[id]),
            .commit_wdata(commit_wdata[id])
        );

        assign exec_sel[id] = dut.core.exec_sel;
        assign mdu_op[id] = dut.core.mdu_op;
        assign alu_result[id] = dut.core.alu_result;
        assign mdu_result[id] = dut.core.mdu_result;
        assign exec_result[id] = dut.core.exec_result;
        assign lsu_alu_result[id] = dut.core.lsu.alu_result;
        assign jalr_alu_result[id] = dut.core.next_address.alu_result;
        assign rf_we[id] = dut.core.rf_we;
        assign pc_en[id] = dut.core.pc_en;
        assign dmem_ren[id] = dut.dmem_ren;
        assign dmem_wen[id] = dut.dmem_wen;
        assign imem_rdata[id] = dut.imem_rdata;
        assign dmem_addr[id] = dut.dmem_addr;
        assign dmem_wdata[id] = dut.dmem_wdata;
        assign dmem_wstrb[id] = dut.dmem_wstrb;
        assign reason_now[id] = dut.core.reason_now;
        for (genvar r = 0; r < 32; r = r + 1)
            assign rf_state[id][r] = dut.core.rf.regs[r];
        for (genvar w = 0; w < DMEM_DEPTH; w = w + 1)
            assign mem_state[id][w] = dut.dmem.mem[w];
    end

    function automatic logic [133:0] trace_payload(input integer id);
        return {commit_pc[id], commit_instr[id], commit_next_pc[id],
                commit_reg_write[id], commit_rd[id], commit_wdata[id]};
    endfunction

    task automatic snapshot(input integer id);
        previous_trace = trace_payload(id);
        for (integer r = 0; r < 32; r = r + 1)
            previous_rf[r] = rf_state[id][r];
        for (integer w = 0; w < DMEM_DEPTH; w = w + 1)
            previous_mem[w] = mem_state[id][w];
    endtask

    // Use the oracle's qualified architectural write, not the actual write
    // enable, to verify every RF entry and every DMEM word after the edge.
    task automatic check_state(
        input integer id,
        input logic exp_we, exp_wen,
        input logic [4:0] exp_rd,
        input logic [31:0] exp_wb, exp_addr, exp_data,
        input logic [3:0] exp_strobe
    );
        logic [31:0] expected_word;
        for (integer r = 0; r < 32; r = r + 1) begin
            if (rf_state[id][r] !== (exp_we && r == exp_rd ? exp_wb : previous_rf[r]))
                $fatal(1, "FAIL scenario %0d RF x%0d changed incorrectly", id, r);
        end
        for (integer w = 0; w < DMEM_DEPTH; w = w + 1) begin
            expected_word = previous_mem[w];
            if (exp_wen && w == ((exp_addr-DMEM_BASE) >> 2)) begin
                for (integer lane = 0; lane < 4; lane = lane + 1)
                    if (exp_strobe[lane])
                        expected_word[8*lane +: 8] = exp_data[8*lane +: 8];
            end
            if (mem_state[id][w] !== expected_word)
                $fatal(1, "FAIL scenario %0d DMEM word %0d expected=%h actual=%h",
                       id, w, expected_word, mem_state[id][w]);
        end
    endtask

    task automatic check_reset(input integer id);
        rst[id] = 1;
        #1;
        snapshot(id);
        if ({pc_en[id], rf_we[id], dmem_ren[id], dmem_wen[id]} !== 4'b0)
            $fatal(1, "FAIL scenario %0d reset did not gate requests", id);
        clk[id] = 1;
        #1;
        if ({halted[id], fault[id], stop_reason[id], commit_valid[id]} !== 7'b0 ||
            debug_pc[id] !== reset_vector(id) || trace_payload(id) !== 134'b0)
            $fatal(1, "FAIL scenario %0d reset did not clear PC/status/trace", id);
        check_state(id, 0, 0, 0, 0, 0, 0, 0);
        checks = checks + 1;
        $display("PASS %04d: reset scenario=%0d pc=%h", checks, id, debug_pc[id]);
        clk[id] = 0;
        #1;
    endtask

    task automatic check_step(
        input integer id,
        input logic [31:0] exp_pc, exp_instr, exp_next_pc,
        input logic exp_valid, exp_we,
        input logic [4:0] exp_rd,
        input logic [31:0] exp_wb,
        input logic exp_ren, exp_wen,
        input logic [31:0] exp_addr, exp_data,
        input logic [3:0] exp_strobe, exp_reason
    );
        logic expected_fault, expected_m;
        logic [31:0] sampled_mdu_result;
        #1;
        snapshot(id);
        if (halted[id] !== 0 || debug_pc[id] !== exp_pc || imem_rdata[id] !== exp_instr)
            $fatal(1, "FAIL scenario %0d fetch expected=%h/%h actual=%h/%h halted=%b",
                   id, exp_pc, exp_instr, debug_pc[id], imem_rdata[id], halted[id]);
        if ({pc_en[id], rf_we[id], dmem_ren[id], dmem_wen[id], reason_now[id]} !==
            {exp_valid, exp_we, exp_ren, exp_wen, exp_reason})
            $fatal(1, "FAIL scenario %0d pc=%h enables/reason expected=%b/%h actual=%b/%h",
                   id, exp_pc, {exp_valid, exp_we, exp_ren, exp_wen}, exp_reason,
                   {pc_en[id], rf_we[id], dmem_ren[id], dmem_wen[id]}, reason_now[id]);
        if ((exp_ren || exp_wen) && dmem_addr[id] !== exp_addr)
            $fatal(1, "FAIL scenario %0d memory address at pc=%h", id, exp_pc);
        if (exp_wen && {dmem_wdata[id], dmem_wstrb[id]} !== {exp_data, exp_strobe})
            $fatal(1, "FAIL scenario %0d store lanes/data at pc=%h", id, exp_pc);

        expected_m = exp_instr[6:0] == 7'h33 && exp_instr[31:25] == 7'h01;
        if ({exec_sel[id], mdu_op[id]} !==
            {expected_m ? EXEC_MDU : EXEC_ALU, expected_m ? exp_instr[14:12] : MDU_MUL})
            $fatal(1, "FAIL scenario %0d pc=%h execute selection", id, exp_pc);
        if (exec_result[id] !== (expected_m ? mdu_result[id] : alu_result[id]))
            $fatal(1, "FAIL scenario %0d pc=%h execution mux", id, exp_pc);
        if (lsu_alu_result[id] !== alu_result[id] || jalr_alu_result[id] !== alu_result[id])
            $fatal(1, "FAIL scenario %0d pc=%h raw ALU address routing", id, exp_pc);
        sampled_mdu_result = expected_m ? mdu_result[id] : 32'b0;
        if (expected_m) begin
            if (!exp_valid || exp_ren || exp_wen || (exp_we && sampled_mdu_result !== exp_wb))
                $fatal(1, "FAIL scenario %0d pc=%h MDU result/side effects", id, exp_pc);
            mdu_commits = mdu_commits + 1;
        end

        clk[id] = 1;
        #1;
        expected_fault = (exp_reason != STOP_NONE && exp_reason != STOP_ECALL && exp_reason != STOP_EBREAK);
        if ({commit_valid[id], halted[id], fault[id], stop_reason[id], debug_pc[id]} !==
            {exp_valid, (exp_reason != STOP_NONE), expected_fault, exp_reason, exp_next_pc})
            $fatal(1, "FAIL scenario %0d pc=%h after edge: valid=%b halted=%b fault=%b reason=%h next=%h",
                   id, exp_pc, commit_valid[id], halted[id], fault[id], stop_reason[id], debug_pc[id]);
        if (exp_valid) begin
            if (trace_payload(id) !== {exp_pc, exp_instr, exp_next_pc, exp_we, exp_rd, exp_wb})
                $fatal(1, "FAIL scenario %0d commit trace at pc=%h expected rd=%d data=%h actual rd=%d data=%h",
                       id, exp_pc, exp_rd, exp_wb, commit_rd[id], commit_wdata[id]);
            traced_commits = traced_commits + 1;
        end else if (trace_payload(id) !== previous_trace)
            $fatal(1, "FAIL scenario %0d invalid trace payload changed", id);
        check_state(id, exp_we, exp_wen, exp_rd, exp_wb, exp_addr, exp_data, exp_strobe);

        checks = checks + 1;
        $display("PASS %04d: step scenario=%0d pc=%h instr=%h next=%h valid=%b we=%b rd=%02d wb=%h ren=%b wen=%b mem_addr=%h mem_data=%h strb=%b halted=%b fault=%b reason=%h exec_sel=%b mdu_op=%b mdu_result=%h",
                 checks, id, exp_pc, exp_instr, debug_pc[id], commit_valid[id],
                 exp_we, exp_rd, exp_wb, exp_ren, exp_wen, exp_addr, exp_data, exp_strobe,
                 halted[id], fault[id], stop_reason[id], expected_m,
                 expected_m ? exp_instr[14:12] : MDU_MUL, sampled_mdu_result);
        clk[id] = 0;
        #1;
    endtask

    task automatic check_halted(input integer id);
        logic [31:0] stopped_pc;
        logic [3:0] stopped_reason;
        logic stopped_fault;
        stopped_pc = debug_pc[id];
        stopped_reason = stop_reason[id];
        stopped_fault = fault[id];
        for (integer i = 0; i < 3; i = i + 1) begin
            #1;
            snapshot(id);
            if ({pc_en[id], rf_we[id], dmem_ren[id], dmem_wen[id]} !== 4'b0)
                $fatal(1, "FAIL scenario %0d halted request side effect", id);
            clk[id] = 1;
            #1;
            if ({halted[id], fault[id], stop_reason[id], debug_pc[id], commit_valid[id]} !==
                {1'b1, stopped_fault, stopped_reason, stopped_pc, 1'b0} ||
                trace_payload(id) !== previous_trace)
                $fatal(1, "FAIL scenario %0d halt state changed", id);
            check_state(id, 0, 0, 0, 0, 0, 0, 0);
            checks = checks + 1;
            $display("PASS %04d: sticky halt scenario=%0d pc=%h fault=%b reason=%h",
                     checks, id, debug_pc[id], fault[id], stop_reason[id]);
            clk[id] = 0;
            #1;
        end
        check_reset(id);
    endtask

    integer fixture, fields, id, previous_id = -1;
    logic [31:0] exp_pc, exp_instr, exp_next_pc, exp_wb, exp_addr, exp_data;
    logic exp_valid, exp_we, exp_ren, exp_wen;
    logic [4:0] exp_rd;
    logic [3:0] exp_strobe, exp_reason;
    integer fixture_rows = 0;

    initial begin
        #100000;
        $fatal(1, "CPU testbench timed out");
    end

    initial begin
        if ($test$plusargs("dump")) begin
            $dumpfile("rv32im_system_top_tb.vcd");
            $dumpvars(0, rv32im_system_top_tb);
        end
        for (integer i = 0; i < NUM_SCENARIOS; i = i + 1)
            check_reset(i);

        fixture = $fopen("verification/programs/rv32im_core_expected.txt", "r");
        if (fixture == 0)
            $fatal(1, "Could not open the independent trace oracle");
        while (!$feof(fixture)) begin
            fields = $fscanf(fixture, "%h %h %h %h %h %h %h %h %h %h %h %h %h %h\n",
                             id, exp_pc, exp_instr, exp_next_pc, exp_valid, exp_we, exp_rd, exp_wb,
                             exp_ren, exp_wen, exp_addr, exp_data, exp_strobe, exp_reason);
            if (fields != 14)
                $fatal(1, "Invalid oracle record %0d", fixture_rows + 1);
            if (id != previous_id) begin
                if (previous_id >= 0)
                    check_halted(previous_id);
                if (id != previous_id + 1 || id >= NUM_SCENARIOS)
                    $fatal(1, "Unexpected scenario order in oracle");
                rst[id] = 0;
                previous_id = id;
            end
            check_step(id, exp_pc, exp_instr, exp_next_pc, exp_valid, exp_we, exp_rd, exp_wb,
                       exp_ren, exp_wen, exp_addr, exp_data, exp_strobe, exp_reason);
            fixture_rows = fixture_rows + 1;
        end
        $fclose(fixture);
        check_halted(previous_id);

        // Reset a running system with a legal store pending at the next edge.
        // Scenario 12 has reset after its prior fault; its first two setup
        // instructions can run again before reset blocks the store.
        rst[12] = 0;
        check_step(12, 32'h340, 32'h000010b7, 32'h344, 1, 1, 1, 32'h1000, 0, 0, 0, 0, 0, 0);
        check_step(12, 32'h344, 32'h05500293, 32'h348, 1, 1, 5, 32'h55, 0, 0, 0, 0, 0, 0);
        if (dmem_wen[12] !== 1 || debug_pc[12] !== 32'h348)
            $fatal(1, "Expected a pending legal store before reset");
        check_reset(12);

        // Repeat a setup instruction, then reset with a legal MDU write
        // pending. The qualified RF write must be suppressed by reset.
        rst[3] = 0;
        check_step(3, 32'h240, 32'h01100293, 32'h244, 1, 1, 5, 32'd17,
                   0, 0, 0, 0, 0, 0);
        if (exec_sel[3] !== EXEC_MDU || rf_we[3] !== 1 || debug_pc[3] !== 32'h244)
            $fatal(1, "Expected a pending legal MDU write before reset");
        check_reset(3);

        if (fixture_rows != 166 || previous_id != NUM_SCENARIOS-1 ||
            traced_commits != 149 || checks != 271 || mdu_commits != 19)
            $fatal(1, "Unexpected coverage rows=%0d commits=%0d checks=%0d",
                   fixture_rows, traced_commits, checks);
        $display("RV32IM committed M instructions: %0d", mdu_commits);
        $display("PASS: all %0d RV32IM system checks passed.", checks);
        $finish;
    end
endmodule
