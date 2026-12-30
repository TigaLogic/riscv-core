`timescale 1ns/1ps

module branch_flush_tb;
    import decode_pkg::*;
    import execute_pkg::*;
    import memory_pkg::*;
    import control_pkg::*;

    logic clk = 0, rst_n = 0, commit_ready = 1;
    wire fetch_valid, fetch_error;
    logic id_hold = 0, ex_hold = 0;
    wire [31:0] fetch_pc, fetch_instr;
    wire stop, fetch_ready, id_valid, id_ready, id_error;
    wire [31:0] id_pc, id_instr;
    wire decode_valid, decode_ready, ex_valid, ex_ready;
    wire execute_valid, execute_ready, mem_valid, mem_ready;
    wire memory_valid, memory_ready, wb_valid, wb_ready;
    id_ex_t decoded, operands;
    ex_mem_t executed, operation;
    mem_wb_t completed, commit;
    wire wb_fire, wb_reg_write, redirect_valid;
    wire [31:0] redirect_pc;
    wire [4:0] wb_rd;
    wire [31:0] wb_data;
    retire_t retire;
    fault_t fault_info;

    logic allow_req = 1, allow_rsp = 1;
    wire req_valid, rsp_ready, ram_ready, ram_valid;
    wire [31:0] req_addr, req_wdata, rsp_rdata;
    wire [3:0] req_wstrb;
    wire req_ready = ram_ready && allow_req;
    wire rsp_valid = ram_valid && allow_rsp;

    wire slot_fetch_valid, slot_id_hold, slot_id_ready, slot_decode_valid;
    wire cancel_ex;
    branch_flush cancel (.memory_fault(memory_pkg::has_fault(completed)), .*);
    pipeline_control slots (
        .fetch_valid(slot_fetch_valid), .id_hold(slot_id_hold),
        .id_ready(slot_id_ready), .decode_valid(slot_decode_valid), .*
    );
    decode_stage id (
        .clk(clk), .rst_n(rst_n), .flush(1'b0), .in_valid(id_valid), .in_ready(id_ready),
        .in_pc(id_pc), .in_instr(id_instr), .in_error(id_error),
        .out_valid(decode_valid), .out_ready(decode_ready), .decoded(decoded),
        .wb_fire(wb_fire), .wb_reg_write(wb_reg_write), .wb_rd(wb_rd), .wb_data(wb_data)
    );
    execute_stage ex (
        .rst_n(rst_n), .flush(cancel_ex), .in_valid(ex_valid), .in_ready(ex_ready),
        .decoded(operands), .out_valid(execute_valid), .out_ready(execute_ready),
        .executed(executed), .redirect_valid(redirect_valid), .redirect_pc(redirect_pc)
    );
    memory_stage mem (
        .clk(clk), .rst_n(rst_n), .in_valid(mem_valid), .in_ready(mem_ready),
        .executed(operation), .out_valid(memory_valid), .out_ready(memory_ready),
        .completed(completed), .req_valid(req_valid), .req_ready(req_ready),
        .req_addr(req_addr), .req_wdata(req_wdata), .req_wstrb(req_wstrb),
        .rsp_valid(rsp_valid), .rsp_ready(rsp_ready), .rsp_rdata(rsp_rdata)
    );
    data_memory_adapter #(.DMEM_ADDR_WIDTH(3)) adapter (
        .clk(clk), .rst_n(rst_n), .req_valid(req_valid && allow_req), .req_ready(ram_ready),
        .req_addr(req_addr), .req_wdata(req_wdata), .req_wstrb(req_wstrb),
        .rsp_valid(ram_valid), .rsp_ready(rsp_ready && allow_rsp), .rsp_rdata(rsp_rdata)
    );
    writeback_stage wb (
        .clk(clk), .rst_n(rst_n), .in_valid(wb_valid), .in_ready(wb_ready),
        .completed(commit), .commit_ready(commit_ready), .wb_fire(wb_fire),
        .wb_reg_write(wb_reg_write), .wb_rd(wb_rd), .wb_data(wb_data),
        .stop(stop), .retire(retire), .fault_info(fault_info)
    );

    // Ordered bus. Accepted requests survive redirects and must be discarded by IF.
    logic [31:0] rom [0:63];
    logic [31:0] bus [0:511];
    integer issued, returned, cycles, mode, redirects, retired, writes, rf_writes;
    integer held_cycles, stale_late, stale_same, held_issue, cancellations;
    logic [31:0] seed;
    wire i_valid, i_ready, r_valid, r_ready;
    wire [31:0] i_pc;
    wire [31:0] response_pc = bus[returned];
    wire old_path = response_pc == 20;
    wire block_req = mode == 1 && i_pc == 20 && redirects == 0;
    wire block_rsp = old_path && redirects == 0 &&
                     (mode == 2 || (mode == 3 && !redirect_valid));
    assign i_ready = !block_req && (mode < 4 || seed[0]);
    assign r_valid = returned < issued && !block_rsp && (mode < 4 || seed[1]);
    fetch_stage front (
        .clk(clk), .rst_n(rst_n), .redirect_valid(redirect_valid), .redirect_pc(redirect_pc),
        .req_valid(i_valid), .req_ready(i_ready), .req_pc(i_pc),
        .rsp_valid(r_valid), .rsp_ready(r_ready), .rsp_instr(rom[response_pc[7:2]]),
        .rsp_error(old_path && mode >= 1 && mode <= 3),
        .out_valid(fetch_valid), .out_ready(fetch_ready), .out_pc(fetch_pc),
        .out_instr(fetch_instr), .out_error(fetch_error)
    );

    localparam logic [31:0] GUARD = 32'hdeadbeef;
    localparam logic [31:0] BAD_SW = 32'h0020a223; // sw x2,4(x1)
    localparam logic [31:0] BAD_RD = 32'h06300f93; // addi x31,x0,99
    localparam logic [31:0] HALT = 32'h00100073;
    logic [31:0] trace_pc [0:31], trace_next [0:31];
    logic [31:0] from_pc [0:7], to_pc [0:7];
    integer expected_count, expected_redirects;
    integer runs = 0, total_redirects = 0, total_writes = 0, total_retired = 0;
    integer total_blocked = 0, total_cancelled = 0, total_rf = 0;
    logic wait_for_target, waiting_request;
    logic [31:0] waiting_pc;
    logic [31:0] first_pc;
    logic expect_write;
    logic [31:0] expected_data;
    logic [4:0] expected_rd;

    task automatic expect_pc(input logic [31:0] pc, next_pc, input logic taken);
        trace_pc[expected_count] = pc;
        trace_next[expected_count] = next_pc;
        expected_count++;
        if (taken) begin
            from_pc[expected_redirects] = pc;
            to_pc[expected_redirects] = next_pc;
            expected_redirects++;
        end
    endtask

    task automatic program_image;
        integer i;
        begin
            for (i=0; i<64; i++) rom[i] = 32'hffff_ffff;
            rom[0]  = 32'h000100b7; // lui x1,0x10
            rom[1]  = 32'h00100113; // addi x2,x0,1
            rom[2]  = 32'h0020a023; // sw x2,0(x1), older than first branch
            // For each funct3, test a taken branch and a fall-through.
            case (mode % 6)
                0: begin rom[3] = 32'h00210663; rom[6] = 32'h00200463; end // BEQ
                1: begin rom[3] = 32'h00201663; rom[6] = 32'h00211463; end // BNE
                2: begin rom[3] = 32'h00204663; rom[6] = 32'h00014463; end // BLT
                3: begin rom[3] = 32'h00015663; rom[6] = 32'h00205463; end // BGE
                4: begin rom[3] = 32'h00206663; rom[6] = 32'h00016463; end // BLTU
                5: begin rom[3] = 32'h00017663; rom[6] = 32'h00207463; end // BGEU
                default: ;
            endcase
            rom[4]  = BAD_SW;
            rom[5]  = BAD_RD;
            rom[7]  = 32'h00900193; // addi x3,x0,9
            rom[8]  = 32'h00c0026f; // jal x4,+12
            rom[9]  = BAD_RD;
            rom[10] = BAD_SW;
            rom[11] = 32'h04100293; // addi x5,x0,65
            rom[12] = 32'h00028367; // jalr x6,0(x5) -> 64
            rom[13] = BAD_SW;
            rom[14] = BAD_RD;
            rom[16] = 32'h00300393; // addi x7,x0,3
            rom[17] = 32'hfff38393; // addi x7,x7,-1
            rom[18] = 32'hfe039ee3; // bne x7,x0,-4
            rom[19] = 32'h0030a423; // sw x3,8(x1)
            rom[20] = HALT;
            rom[21] = BAD_SW;
            expected_count = 0;
            expected_redirects = 0;
            expect_pc(0,4,0);
            expect_pc(4,8,0);
            expect_pc(8,12,0);
            expect_pc(12,24,1);
            expect_pc(24,28,0);
            expect_pc(28,32,0);
            expect_pc(32,44,1);
            expect_pc(44,48,0);
            expect_pc(48,64,1);
            expect_pc(64,68,0);
            repeat (2) begin
                expect_pc(68,72,0);
                expect_pc(72,68,1);
            end
            expect_pc(68,72,0);
            expect_pc(72,76,0);
            expect_pc(76,80,0);
        end
    endtask

    // Expected write events are independent of instruction decode and WB.
    task automatic check_write(input logic [31:0] pc, input integer seq);
        begin
            expect_write = 1;
            case (pc)
                0:  begin expected_rd = 1; expected_data = 32'h10000; end
                4:  begin expected_rd = 2; expected_data = 1; end
                28: begin expected_rd = 3; expected_data = 9; end
                32: begin expected_rd = 4; expected_data = 36; end
                44: begin expected_rd = 5; expected_data = 65; end
                48: begin expected_rd = 6; expected_data = 52; end
                64: begin expected_rd = 7; expected_data = 3; end
                68: begin expected_rd = 7; expected_data = (15-seq)/2; end
                default: begin expect_write = 0; expected_rd = 0; expected_data = 0; end
            endcase
            if ({id.rf.reg_write,wb_reg_write,retire.retire_rd_we} !== {3{expect_write}} ||
                (expect_write && {id.rf.rd,id.rf.wb_data} !== {expected_rd,expected_data}))
                $fatal(1,"wrong RF event pc=%h rd=%d data=%h",pc,id.rf.rd,id.rf.wb_data);
            if (expect_write) rf_writes++;
        end
    endtask

    task automatic sample;
        logic [31:0] old_pc;
        logic fired, pop, push;
        begin
            #3;
            if (cycles > 600) $fatal(1,"timeout mode=%d retired=%d",mode,retired);
            fired = redirect_valid;
            pop = rst_n && r_valid && r_ready;
            push = rst_n && i_valid && i_ready;
            old_pc = operands.pc;
            if (rst_n) begin
                if (waiting_request && {i_valid,i_pc} !== {1'b1,waiting_pc})
                    $fatal(1,"held fetch request changed");
                waiting_request = i_valid && !i_ready;
                waiting_pc = i_pc;
                // Younger tokens may sit in EX behind an older fault, but only cancelled.
                if (ex_valid && !cancel_ex && (operands.instr === BAD_SW || operands.instr === BAD_RD))
                    $fatal(1,"wrong path reached EX pc=%h",operands.pc);
                if (cancel_ex && {execute_valid,redirect_valid} !== 0)
                    $fatal(1,"cancelled EX produced output pc=%h",operands.pc);
                if (mem_valid && (operation.instr === BAD_SW || operation.instr === BAD_RD))
                    $fatal(1,"wrong path reached MEM pc=%h",operation.pc);
                if (stop && {redirect_valid,req_valid,wb_fire,id.rf.reg_write} !== 0)
                    $fatal(1,"stop lost priority");
                if (ex_valid && !ex_ready && redirect_valid !== 0)
                    $fatal(1,"blocked EX redirect");
                if (redirect_valid) begin
                    if ({ex_valid,ex_ready,execute_valid,execute_ready} !== 4'hf ||
                        redirects >= expected_redirects || operands.pc !== from_pc[redirects] ||
                        redirect_pc !== to_pc[redirects] || wait_for_target)
                        $fatal(1,"redirect %d pc=%h target=%h",redirects,operands.pc,redirect_pc);
                    if ({fetch_valid,slot_fetch_valid,slot_id_hold,slot_id_ready,slot_decode_valid} !== 5'b00010)
                        $fatal(1,"redirect admission");
                    if (slots.ifid_valid) cancellations++;
                    wait_for_target = 1;
                    first_pc = redirect_pc;
                end
                if (fetch_valid && fetch_ready && wait_for_target) begin
                    if (fetch_pc !== first_pc || fetch_error !== 0)
                        $fatal(1,"stale delivery %h expected %h",fetch_pc,first_pc);
                    wait_for_target = 0;
                end
                if (r_valid && r_ready) begin
                    if (old_path && redirects != 0) stale_late++;
                    if (old_path && redirect_valid) stale_same++;
                end
                if (i_valid && i_ready) begin
                    if (mode == 1 && i_pc == 20 && redirects > 0) held_issue++;
                    bus[issued] = i_pc;
                end
                if (adapter.ram.en !== (req_valid && req_ready)) $fatal(1,"RAM handshake");
                if (req_valid && (operation.pc !== 8 && operation.pc !== 76))
                    $fatal(1,"wrong-path request pc=%h",operation.pc);
                if (adapter.ram.en && |adapter.ram.wstrb) begin
                    if (writes > 1 || adapter.ram.wstrb !== 4'hf ||
                        adapter.ram.word_addr !== writes*2 || adapter.ram.wdata !== (writes ? 9 : 1))
                        $fatal(1,"RAM write %d pc=%h",writes,operation.pc);
                    writes++;
                end
                if (id.rf.reg_write !== wb_reg_write || id.rf.reg_write !== (wb_fire && commit.reg_write))
                    $fatal(1,"RF enable");
                if (wb_fire) begin
                    if (retired >= expected_count || retire.retire_order !== retired ||
                        retire.retire_pc !== trace_pc[retired] || retire.retire_next_pc !== trace_next[retired] ||
                        retire.retire_instr !== rom[trace_pc[retired] >> 2])
                        $fatal(1,"retirement mode=%0d order=%0d pc=%h next=%h",mode,retired,
                               retire.retire_pc,retire.retire_next_pc);
                    check_write(retire.retire_pc,retired);
                    retired++;
                end
            end
            #1 clk = 1;
            #1 clk = 0;
            if (pop) returned++;
            if (push) issued++;
            if (fired) redirects++;
            if (fired && ({slots.ifid_valid,slots.idex_valid,mem_valid,operation.pc} !==
                          {3'b001,old_pc}))
                $fatal(1,"redirect lost owner or retained younger slot");
            cycles++;
        end
    endtask

    task automatic run_case(input integer scenario);
        integer hold_count, fault_wait, jump_wait;
        begin
            mode = scenario;
            program_image();
            if (mode < 0) begin
                expected_count = 3;
                expected_redirects = 0;
                // An older fault reaches WB while a younger jump waits for EX.
                if (mode == -4) begin
                    rom[3] = 32'h00002103; // lw x2,0(x0), address fault first visible in MEM
                    rom[4] = 32'h00c0026f;
                end else if (mode == -1) begin
                    rom[3] = 32'h00000073;
                    rom[4] = 32'h00c0026f;
                end else if (mode == -3)
                    rom[3] = 32'h00e00267; // jalr x4,14(x0)
                else
                    rom[3] = 32'h0020026f; // jal x4,+2 (misaligned)
            end
            rst_n = 0;
            issued = 0;
            returned = 0;
            retired = 0;
            cycles = 0;
            writes = 0;
            rf_writes = 0;
            redirects = 0;
            wait_for_target = 0;
            waiting_request = 0;
            stale_late = 0;
            stale_same = 0;
            held_issue = 0;
            held_cycles = 0;
            cancellations = 0;
            hold_count = 0;
            fault_wait = 0;
            jump_wait = 0;
            seed = 32'h739abc11 ^ scenario;
            adapter.ram.mem[0] = GUARD;
            adapter.ram.mem[1] = GUARD;
            adapter.ram.mem[2] = GUARD;
            id.rf.regs[31] = GUARD;
            id.rf.regs[4] = GUARD;
            sample();
            rst_n = 1;
            while (!fault_info.fault) begin
                seed = {seed[30:0],seed[31]^seed[21]^seed[1]^seed[0]};
                allow_req = mode < 4 || seed[2];
                allow_rsp = mode < 4 || seed[3];
                commit_ready = mode < 4 || seed[4];
                ex_hold = mode >= 4 && &seed[6:5];
                id_hold = mode >= 4 && &seed[8:7];
                if (mode < 4 && slots.idex_valid && slots.resident.pc == 12 && hold_count < 6) begin
                    allow_rsp = 0;
                    hold_count++;
                    held_cycles++;
                end
                if ((mode == -1 || mode == -4) && mem_valid && operation.pc == 12 && fault_wait < 4) begin
                    commit_ready = 0;
                    #1;
                    if ({cancel_ex,slots.idex_valid,redirect_valid,execute_valid,wb_valid} !== 5'b11001 ||
                        slots.resident.pc !== 16) $fatal(1,"older fault under WB backpressure");
                    fault_wait++;
                end
                if (mode < 4 && slots.idex_valid && slots.resident.pc == 32 && jump_wait < 5) begin
                    ex_hold = 1;
                    jump_wait++;
                end
                if (mode == 0 && slots.idex_valid && slots.resident.pc == 12)
                    id_hold = 1;
                sample();
            end
            repeat (5) sample();
            if (retired != expected_count || redirects != expected_redirects ||
                writes != (mode < 0 ? 1 : 2) || rf_writes != (mode < 0 ? 2 : 10) ||
                adapter.ram.mem[0] !== 1 || adapter.ram.mem[1] !== GUARD ||
                adapter.ram.mem[2] !== (mode < 0 ? GUARD : 32'd9) || id.rf.regs[31] !== GUARD)
                $fatal(1,"effects mode=%0d retired=%0d redirects=%0d writes=%0d RF=%0d",mode,
                       retired,redirects,writes,rf_writes);
            if (mode >= 0) begin
                if (fault_info.fault_cause !== EBREAK || fault_info.fault_pc !== 80 ||
                    wait_for_target || id.rf.regs[4] !== 36 || id.rf.regs[6] !== 52 ||
                    id.rf.regs[7] !== 0) $fatal(1,"wrong halt or link");
                if (mode < 4 && (held_cycles != 6 || jump_wait != 5 || cancellations == 0))
                    $fatal(1,"missing stalled collision");
                if (mode == 1 && held_issue != 1) $fatal(1,"stale request not accepted");
                if (mode == 2 && stale_late != 1) $fatal(1,"no late response");
                if (mode == 3 && stale_same != 1) $fatal(1,"no simultaneous response");
            end else begin
                if (id.rf.regs[4] !== GUARD || fault_info.fault_pc !== 12) $fatal(1,"fault PC");
                if (mode == -1 && (fault_info.fault_cause !== ECALL || fault_wait != 4)) $fatal(1,"older fault");
                if (mode == -4 && (fault_info.fault_cause !== LOAD_ACCESS || fault_wait != 4))
                    $fatal(1,"late MEM fault lost");
                if ((mode == -2 || mode == -3) && (fault_info.fault_cause !== INSTR_MISALIGNED ||
                    fault_info.fault_addr !== 14)) $fatal(1,"bad target");
            end
            total_cancelled += cancellations;
            total_redirects += redirects;
            total_retired += retired;
            total_blocked += held_cycles;
            total_writes += writes;
            total_rf += rf_writes;
            runs++;
        end
    endtask

    integer k;
    initial begin
        for (k=-4; k<20; k++) run_case(k);
        $display("PASS: branch_flush %0d runs %0d redirects %0d cancellations %0d retired %0d RF writes %0d RAM writes",
                 runs,total_redirects,total_cancelled,total_retired,total_rf,total_writes);
        $finish;
    end
endmodule
