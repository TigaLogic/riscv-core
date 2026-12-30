`timescale 1ns/1ps

module writeback_stage_tb;
    import memory_pkg::*;
    import control_pkg::*;
    import decode_pkg::*;

    logic clk = 0, rst_n = 0, commit_ready = 1, push = 0;
    mem_wb_t payload, completed;
    wire slot_ready, in_valid, in_ready;
    wire wb_fire, wb_reg_write, stop;
    wire [4:0] wb_rd;
    wire [31:0] wb_data;
    retire_t retire;
    fault_t fault_info;
    id_ex_t decoded;
    always #5 clk = ~clk;

    pipeline_register #(.WIDTH($bits(mem_wb_t))) slot (
        .clk(clk), .rst_n(rst_n), .flush(1'b0),
        .in_valid(push), .in_ready(slot_ready), .in_data(payload),
        .out_valid(in_valid), .out_ready(in_ready), .out_data(completed)
    );
    writeback_stage dut (.*);
    // add x6,x5,x5: observe both read ports before and after the WB edge.
    decode_stage id (
        .clk(clk), .rst_n(rst_n), .flush(1'b0), .in_valid(1'b1), .in_ready(),
        .in_pc(32'h1234), .in_instr(32'h00528333), .in_error(1'b0),
        .out_valid(), .out_ready(1'b1), .decoded(decoded),
        .wb_fire(wb_fire), .wb_reg_write(wb_reg_write), .wb_rd(wb_rd), .wb_data(wb_data)
    );

    integer retired = 0, writes = 0, faults = 0;
    always @(posedge clk) begin
        if (retire.retire_valid) retired++;
        if (id.write) writes++;
        if (in_valid && in_ready && stop) faults++;
        if (id.write !== retire.retire_rd_we || wb_fire !== retire.retire_valid ||
            (id.write && (wb_rd == 0 || !wb_fire || stop)))
            $fatal(1,"RF event mismatch");
    end

    task automatic tick;
        @(posedge clk);
        #1;
    endtask

    task automatic quiet(input logic [63:0] order);
        #1;
        if ({wb_fire,wb_reg_write,wb_rd,wb_data,retire.retire_valid,retire.retire_rd_we,
            retire.retire_mem_rmask,retire.retire_mem_wstrb,retire.retire_order} !==
            {49'b0,order})
            $fatal(1,"unexpected event or order, expected %d got %d",order,retire.retire_order);
    endtask

    task automatic restart;
        rst_n = 0;
        push = 0;
        commit_ready = 1;
        tick();
        quiet(0);
        if ({stop,in_ready,in_valid} !== 0 || fault_info !== '0) $fatal(1,"reset");
        rst_n = 1;
    endtask

    task automatic enqueue(input mem_wb_t item);
        payload = item;
        push = 1;
        #1;
        if (slot_ready !== 1) $fatal(1,"blocked enqueue");
        tick();
        push = 0;
    endtask

    task automatic normal(input logic [63:0] order, input mem_wb_t expected, input logic we);
        retire_t model;
        model = '0;
        model.retire_valid = 1;
        model.retire_order = order;
        model.retire_pc = expected.pc;
        model.retire_instr = expected.instr;
        model.retire_next_pc = expected.next_pc;
        model.retire_rd_we = we;
        model.retire_rd_addr = we ? expected.rd : 0;
        model.retire_rd_data = we ? expected.result : 0;
        model.retire_mem_addr = expected.mem_addr;
        model.retire_mem_rmask = expected.mem_rmask;
        model.retire_mem_wstrb = expected.mem_wstrb;
        model.retire_mem_rdata = expected.mem_rdata;
        model.retire_mem_wdata = expected.mem_wdata;
        #1;
        if (retire !== model || fault_info !== '0 ||
            {in_ready,wb_fire,wb_reg_write,wb_rd,wb_data,stop} !==
            {2'b11,we,model.retire_rd_addr,model.retire_rd_data,1'b0})
            $fatal(1,"retire mismatch order %d got=%h expected=%h",order,retire,model);
    endtask

    task automatic read_both(input logic [31:0] expected);
        #1;
        if ({decoded.rs1_data,decoded.rs2_data} !== {expected,expected})
            $fatal(1,"WB to ID expected %h",expected);
    endtask

    mem_wb_t alu, load, store, jump, drop, branch_op, bad;
    task automatic stop_case(input fault_cause_t expected_cause, input logic [31:0] addr);
        fault_t expected;
        begin
            restart();
            enqueue(alu);
            normal(0,alu,1);
            enqueue(bad);
            commit_ready = 0;
            repeat (3) begin
                quiet(1);
                if ({stop,in_ready,slot_ready} !== 3'b100 || fault_info !== '0)
                    $fatal(1,"pending fault %d",expected_cause);
                read_both(alu.result);
                tick();
            end
            commit_ready = 1;
            quiet(1);
            if ({stop,in_ready} !== 2'b11) $fatal(1,"fault acceptance");
            tick();
            expected = '0;
            expected.fault = 1;
            expected.fault_cause = expected_cause;
            expected.fault_pc = bad.pc;
            expected.fault_addr = addr;
            expected.fault_instr_valid = !bad.fetch_error;
            expected.fault_instr = bad.fetch_error ? 0 : bad.instr;
            // Even if a younger token reaches the slot it must never commit.
            enqueue(load);
            repeat (5) begin
                quiet(1);
                if ({stop,in_ready,slot_ready} !== 3'b100 || fault_info !== expected)
                    $fatal(1,"sticky fault %d got=%h expected=%h",expected_cause,fault_info,expected);
                read_both(alu.result);
                tick();
            end
        end
    endtask

    initial begin
        alu = '0;
        alu.pc = 32'h1000;
        alu.instr = 32'h02a00293;
        alu.next_pc = 32'h1004;
        alu.rd = 5;
        alu.reg_write = 1;
        alu.result = 42;
        load = alu;
        load.pc = 32'h1004;
        load.next_pc = 32'h1008;
        load.instr = 32'h00308283;
        load.mem_addr = 32'h10003;
        load.mem_rmask = 4'b1000;
        load.mem_rdata = 32'h80765432;
        load.result = 32'hffffff80;
        store = '0;
        store.pc = 32'h1008;
        store.next_pc = 32'h100c;
        store.instr = 32'h00509123;
        store.mem_addr = 32'h10002;
        store.mem_wstrb = 4'b1100;
        store.mem_wdata = 32'hff800000;
        jump = alu;
        jump.pc = 32'h100c;
        jump.instr = 32'h008002ef;
        jump.next_pc = 32'h1014;
        jump.result = 32'h1010;
        drop = load;
        drop.rd = 0;
        drop.instr = 32'h00308003;
        branch_op = '0;
        branch_op.pc = 32'h1014;
        branch_op.next_pc = 32'h1010;
        branch_op.instr = 32'hfe000ee3;
        restart();
        quiet(0);
        enqueue(alu);
        normal(0,alu,1);
        read_both(42);
        enqueue(load);
        commit_ready = 0;
        repeat (4) begin
            quiet(1);
            read_both(42);
            tick();
        end
        commit_ready = 1;
        normal(1,load,1);
        read_both(load.result);
        enqueue(store);
        read_both(load.result);
        commit_ready = 0;
        repeat (2) begin
            quiet(2);
            tick();
        end
        commit_ready = 1;
        normal(2,store,0);
        enqueue(jump);
        normal(3,jump,1);
        enqueue(drop);
        normal(4,drop,0);
        read_both(jump.result);
        enqueue(branch_op);
        normal(5,branch_op,0);
        alu.rd = 31;
        alu.instr = 32'h02a00f93;
        enqueue(alu);
        normal(6,alu,1);
        tick();
        if (id.rf.regs[31] !== 42) $fatal(1,"x31 write");
        alu.rd = 5;
        alu.instr = 32'h02a00293;
        repeat (3) begin
            quiet(7);
            tick();
        end
        if (retired != 7 || writes != 4) $fatal(1,"normal counts");

        // Keep write intent and trace masks asserted to exercise WB's own guard.
        bad = load;
        bad.mem_wstrb = 4'hf;
        bad.result = 32'hdeadbeef;
        bad.fetch_error = 1;
        bad.illegal_instr = 1;
        stop_case(INSTR_ACCESS,bad.pc);
        bad.pc = 32'h1002;
        stop_case(INSTR_MISALIGNED,bad.pc);
        bad.pc = 32'h1004;
        bad.fetch_error = 0;
        bad.instr = 32'hffffffff;
        stop_case(ILLEGAL_INSTR,0);
        bad.illegal_instr = 0;
        bad.ecall_req = 1;
        bad.instr = 32'h00000073;
        stop_case(ECALL,0);
        bad.ecall_req = 0;
        bad.ebreak_req = 1;
        bad.instr = 32'h00100073;
        stop_case(EBREAK,0);
        bad.ebreak_req = 0;
        bad.target_misaligned = 1;
        bad.next_pc = 32'h2002;
        bad.instr = 32'h002002ef;
        stop_case(INSTR_MISALIGNED,bad.next_pc);
        bad.target_misaligned = 0;
        bad.mem_addr = 32'h18002;
        bad.load_misaligned = 1;
        bad.load_access = 1;
        stop_case(LOAD_MISALIGNED,bad.mem_addr);
        bad.load_misaligned = 0;
        bad.mem_addr = 32'h18000;
        stop_case(LOAD_ACCESS,bad.mem_addr);
        bad.load_access = 0;
        bad.store_access = 1;
        bad.store_misaligned = 1;
        bad.mem_addr = 32'hffff_ffff;
        stop_case(STORE_MISALIGNED,bad.mem_addr);
        bad.store_misaligned = 0;
        bad.mem_addr = 32'h0000_fffc;
        stop_case(STORE_ACCESS,bad.mem_addr);

        restart();
        enqueue(load);
        restart();
        read_both(42);
        enqueue(bad);
        restart();
        enqueue(alu);
        normal(0,alu,1);
        tick();
        quiet(1);
        if (retired != 18 || writes != 15 || faults != 10)
            $fatal(1,"counts %d %d %d",retired,writes,faults);
        $display("PASS: writeback_stage retirement, RF and faults %0d commits %0d writes %0d stops",retired,writes,faults);
        $finish;
    end
endmodule
