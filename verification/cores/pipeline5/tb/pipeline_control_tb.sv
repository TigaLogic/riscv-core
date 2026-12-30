`timescale 1ns/1ps

module pipeline_control_tb;
    import decode_pkg::*;
    import execute_pkg::*;
    import memory_pkg::*;
    import control_pkg::*;

    logic clk = 0, rst_n = 0, commit_ready = 1;
    logic fetch_valid = 0, fetch_error = 0, id_hold = 0, ex_hold = 0;
    logic [31:0] fetch_pc, fetch_instr;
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

    pipeline_control slots (.*);
    decode_stage id (
        .clk(clk), .rst_n(rst_n), .flush(1'b0), .in_valid(id_valid), .in_ready(id_ready),
        .in_pc(id_pc), .in_instr(id_instr), .in_error(id_error),
        .out_valid(decode_valid), .out_ready(decode_ready), .decoded(decoded),
        .wb_fire(wb_fire), .wb_reg_write(wb_reg_write), .wb_rd(wb_rd), .wb_data(wb_data)
    );
    execute_stage ex (
        .rst_n(rst_n), .flush(1'b0), .in_valid(ex_valid), .in_ready(ex_ready),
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

    localparam logic [31:0] LUI = 32'h000100b7; // x1 = DMEM_BASE
    localparam logic [31:0] ADD = 32'h00700293; // addi x5,x0,7
    localparam logic [31:0] LW = 32'h0000a103;  // lw x2,0(x1)
    localparam logic [31:0] SW = 32'h0000a023;  // sw x0,0(x1)
    localparam logic [31:0] YOUNG = 32'h0000a223; // sw x0,4(x1)
    localparam logic [31:0] SENTINEL = 32'hcafe5678;
    integer accepted, retired, requests, writes, rf_writes;
    integer stopped_cases = 0, stalls = 0, cycles = 0;
    logic [31:0] history [0:511];
    wire ram_write = adapter.ram.en && |adapter.ram.wstrb;

    localparam logic [31:0] RAW_STORE = 32'h00522023; // sw x5,0(x4)
    localparam logic [31:0] NEW_X5 = 32'h00d00293; // addi x5,x0,13
    localparam logic [31:0] DOUBLE_X5 = 32'h00528333; // add x6,x5,x5
    localparam logic [31:0] DOUBLE_X2 = 32'h002101b3; // add x3,x2,x2
    localparam logic [31:0] MIX = 32'h002283b3; // add x7,x5,x2
    localparam logic [31:0] BEQ = 32'h00628463; // beq x5,x6,+8
    localparam logic [31:0] LW_ZERO = 32'h0000a003; // lw x0,0(x1)
    localparam logic [31:0] STORE_X2 = 32'h0020a223; // sw x2,4(x1)
    logic [3:0] blocked = 0;
    logic held_resolved = 0;
    logic [64:0] held_fetch;
    id_ex_t held_operands, held_resident;
    ex_mem_t held_operation;
    mem_wb_t held_commit;
    logic waiting_req = 0;
    logic [67:0] held_req;

    // A load hazard must stop both halves of the ID transfer. The consumer
    // must never reach EX while a matching load is still in EX/MEM.
    always @(posedge clk) begin
        if (rst_n && !stop) begin
            if (slots.id_load_wait && {id_valid,decode_valid,id_ready,decode_ready,fetch_ready}
                !== 5'b11000) $fatal(1,"partial ID handshake");
            if (slots.load_wait !== 0) $fatal(1,"unresolved load escaped into EX");
        end
    end

    // Check the resident slots, including cycles hidden by a local hold.
    always @(posedge clk) begin
        if (rst_n) begin
            if (blocked[3] && {wb_valid,commit} !== {1'b1,held_commit})
                $fatal(1,"WB changed under backpressure");
            if (!stop) begin
                if (blocked[2] && {mem_valid,operation} !== {1'b1,held_operation})
                    $fatal(1,"EX/MEM changed under backpressure");
                if (blocked[1] && {slots.idex_valid,slots.resident} !== {1'b1,held_resident})
                    $fatal(1,"ID/EX changed under backpressure");
                if (held_resolved && (slots.load_wait || operands !== held_operands))
                    $fatal(1,"resolved operands changed before EX consumption");
                if (blocked[0] && {slots.ifid_valid,id_pc,id_instr,id_error} !== {1'b1,held_fetch})
                    $fatal(1,"IF/ID changed under backpressure");
            end
            if (waiting_req && {req_valid,req_addr,req_wdata,req_wstrb} !== {1'b1,held_req})
                $fatal(1,"blocked memory request changed");
            if (adapter.ram.en !== (req_valid && req_ready))
                $fatal(1,"RAM enable without request handshake");
            if (stop && (mem.pending || ram_valid))
                $fatal(1,"younger transaction already accepted");
        end
        blocked <= {wb_valid && !wb_ready, mem_valid && !mem_ready,
                    slots.idex_valid && !(ex_valid && ex_ready),
                    slots.ifid_valid && (id_hold || !id_ready)};
        held_fetch <= {id_pc,id_instr,id_error};
        held_resolved <= slots.idex_valid && !slots.load_wait && !(ex_valid && ex_ready);
        held_resident <= slots.resident;
        held_operands <= operands;
        held_operation <= operation;
        held_commit <= commit;
        waiting_req <= req_valid && !req_ready;
        held_req <= {req_addr,req_wdata,req_wstrb};
    end

    task automatic step;
        #4;
        cycles++;
        if (cycles > 5000) $fatal(1,"timeout");
        if (!rst_n) begin
            accepted = 0;
            retired = 0;
            requests = 0;
            writes = 0;
            rf_writes = 0;
            if ({fetch_ready,wb_valid,stop,req_valid,ram_write,wb_fire} !== 0)
                $fatal(1,"reset handshake");
        end else begin
            if (stop && {fetch_ready,id_valid,ex_valid,mem_valid,req_valid,ram_write,
                         memory_ready,wb_reg_write,wb_fire,rsp_ready} !== 0)
                $fatal(1,"side effect during stop");
            if (req_valid && req_ready) requests++;
            if (ram_write) begin
                if (adapter.ram.wstrb !== 4'hf) $fatal(1,"wrong lanes");
                if (operation.instr == STORE_X2) begin
                    if (adapter.ram.word_addr !== 1 || adapter.ram.wdata !== 32'h12345678)
                        $fatal(1,"load to store data");
                end else if (operation.instr == RAW_STORE) begin
                    if (adapter.ram.word_addr !== 1 || adapter.ram.wdata !== 13)
                        $fatal(1,"forwarded store address/data");
                end else if (adapter.ram.word_addr !== 0 || adapter.ram.wdata !== 0)
                    $fatal(1,"wrong RAM write");
                writes++;
            end
            if (wb_reg_write) rf_writes++;
            if (wb_fire) begin
                if (retired >= accepted || retire.retire_order !== retired ||
                    retire.retire_pc !== retired*4 || retire.retire_instr !== history[retired] ||
                    retire.retire_valid !== 1 || wb_reg_write !== (history[retired] != SW && history[retired] != RAW_STORE &&
                                       history[retired] != BEQ && history[retired] != LW_ZERO &&
                                       history[retired] != STORE_X2))
                    $fatal(1,"retirement mismatch at %0d",retired);
                if (history[retired] == SW && retire.retire_mem_wstrb !== 4'hf)
                    $fatal(1,"missing store trace");
                retired++;
            end
            if (fetch_valid && fetch_ready) begin
                history[accepted] = fetch_instr;
                accepted++;
            end
            if (fetch_valid && !fetch_ready && !stop) stalls++;
        end
        #1 clk = 1;
        #1 clk = 0;
        fetch_pc = accepted*4;
    endtask

    task automatic send(input logic [31:0] word);
        integer before_count;
        before_count = accepted;
        fetch_valid = 1;
        fetch_instr = word;
        while (accepted == before_count) step();
        fetch_valid = 0;
    endtask

    task automatic restart;
        rst_n = 0;
        fetch_valid = 0;
        id_hold = 0;
        ex_hold = 0;
        allow_req = 1;
        allow_rsp = 1;
        commit_ready = 1;
        step();
        rst_n = 1;
        send(LUI);
        repeat (4) step();
        if (retired != 1 || id.rf.regs[1] !== 32'h10000 || fault_info !== '0)
            $fatal(1,"restart failed");
    endtask

    task automatic waiting_in_id(input logic [31:0] word);
        #1;
        if ({slots.id_load_wait,decode_ready,fetch_ready,id_valid,decoded.instr} !==
            {4'b1001,word}) $fatal(1,"expected ID interlock %h",word);
    endtask

    task automatic stop_test(input logic [31:0] bad, input fault_cause_t cause,
                             input integer wait_cycles);
        integer i;
        begin
            restart();
            send(ADD);
            send(bad);
            send(YOUNG);
            send(SW);
            // The older ADD retires as the fault and younger store advance.
            step();
            commit_ready = wait_cycles == 0;
            fetch_valid = 1;
            fetch_instr = ADD;
            #1;
            if (operation.instr !== YOUNG || operation.mem_write !== 1 ||
                {stop,wb_valid,req_valid,ram_write} !== 4'b1100 || commit.instr !== bad)
                $fatal(1,"missing same-cycle fault/store collision %h",bad);
            for (i=0; i<wait_cycles; i++) begin
                step();
                if ({wb_valid,stop,wb_ready,fault_info.fault} !== 4'b1100 ||
                    commit.instr !== bad) $fatal(1,"fault lost under backpressure");
            end
            commit_ready = 1;
            step();
            repeat (4) begin
                if ({stop,wb_valid,fault_info.fault} !== 3'b101 ||
                    fault_info.fault_pc !== 8 || fault_info.fault_cause !== cause)
                    $fatal(1,"first fault %h",bad);
                step();
            end
            if (retired != 2 || rf_writes != 2 || requests != 0 || writes != 0 ||
                adapter.ram.mem[1] !== SENTINEL) $fatal(1,"younger side effect");
            stopped_cases++;
        end
    endtask

    // One EX producer cycle, request cycles, then response cycles. Release
    // on the actual MEM/WB transfer, even with stalled WB in the next cycle.
    task automatic delayed_load(input integer req_delay, rsp_delay, wb_delay);
        begin
            restart();
            adapter.ram.mem[0] = 32'h12345678;
            allow_req = 0;
            allow_rsp = 0;
            send(ADD);
            send(LW);
            send(DOUBLE_X2);
            waiting_in_id(DOUBLE_X2);
            if (!ex_valid || !operands.mem_read || !ex_ready) $fatal(1,"EX producer");
            step();
            commit_ready = 0; // Older ADD occupies MEM/WB.
            repeat (req_delay) begin
                waiting_in_id(DOUBLE_X2);
                if (!req_valid || req_ready || requests != 0) $fatal(1,"request wait");
                step();
            end
            allow_req = 1;
            waiting_in_id(DOUBLE_X2);
            step();
            repeat (rsp_delay) begin
                waiting_in_id(DOUBLE_X2);
                if (req_valid || rsp_valid || requests != 1) $fatal(1,"response wait");
                step();
            end
            allow_rsp = 1;
            repeat (wb_delay) begin
                waiting_in_id(DOUBLE_X2);
                if ({rsp_valid,memory_valid,memory_ready,wb_valid} !== 4'b1101)
                    $fatal(1,"response accepted while WB blocked");
                step();
            end
            commit_ready = 1;
            #1;
            if ({slots.id_load_wait,memory_valid,memory_ready,decode_valid,decode_ready} !== 5'b01111)
                $fatal(1,"missed same-edge release");
            step();
            commit_ready = 0;
            #1;
            if ({ex_valid,wb_valid,wb_fire,executed.result} !== {3'b110,32'h2468acf0})
                $fatal(1,"consumer must use resident WB without retirement");
            step();
            commit_ready = 1;
            repeat (6) step();
            if (requests != 1 || writes != 0 || retired != 4 || id.rf.regs[3] !== 32'h2468acf0)
                $fatal(1,"delayed load final state");
        end
    endtask

    task automatic no_dependency(input logic [31:0] producer, consumer, expected);
        restart();
        allow_rsp = 0;
        send(producer);
        send(consumer);
        #1;
        if ({slots.id_load_wait,decode_ready,fetch_ready} !== 3'b011)
            $fatal(1,"false ID hazard %h",consumer);
        step();
        #1;
        if ({ex_valid,slots.load_wait,executed.result} !== {2'b10,expected})
            $fatal(1,"false EX hazard %h",consumer);
        repeat (3) step();
        allow_rsp = 1;
        repeat (6) step();
        if (retired != 3 || requests != 1 || id.rf.regs[3] !== expected)
            $fatal(1,"independent result");
    endtask

    integer i, expected_req, expected_wr;
    logic [31:0] seed = 32'h541a8ce3;
    initial begin
        adapter.ram.mem[0] = 32'habcd1234;
        adapter.ram.mem[1] = SENTINEL;
        stop_test(32'h00000073,ECALL,0);
        stop_test(32'h00100073,EBREAK,4);
        stop_test(32'hffffffff,ILLEGAL_INSTR,2);
        stop_test(32'h0010a103,LOAD_MISALIGNED,3);
        stop_test(32'h00002103,LOAD_ACCESS,1);
        stop_test(32'h00002023,STORE_ACCESS,5);

        // An older store may complete while the fault waits behind it.
        restart();
        send(SW);
        send(32'h00000073);
        send(YOUNG);
        allow_req = 0;
        repeat (3) step();
        allow_req = 1;
        allow_rsp = 0;
        step();
        repeat (4) step();
        if (requests != 1 || writes != 1 || stop || adapter.ram.mem[0] !== 0)
            $fatal(1,"older store");
        allow_rsp = 1;
        step();
        commit_ready = 0;
        repeat (4) step();
        if (stop || retired != 1 || !wb_valid) $fatal(1,"older WB blocked");
        commit_ready = 1;
        step();
        repeat (5) step();
        if (retired != 2 || writes != 1 || requests != 1 || !fault_info.fault ||
            fault_info.fault_pc !== 8 || adapter.ram.mem[1] !== SENTINEL)
            $fatal(1,"older drain");

        // Cancel a read awaiting a response and a younger store at reset.
        restart();
        allow_rsp = 0;
        send(LW);
        send(YOUNG);
        repeat (3) step();
        if (requests != 1 || !ram_valid) $fatal(1,"pending read");
        restart();
        if (ram_valid || adapter.ram.mem[1] !== SENTINEL) $fatal(1,"reset leak");

        // Older x5=7 in WB, younger x5=13 in MEM, both EX sources read x5.
        restart();
        send(ADD);
        send(NEW_X5);
        send(DOUBLE_X5);
        step();
        ex_hold = 1;
        repeat (7) begin
            #1;
            if ({operands.rs1_data,operands.rs2_data} !== {32'd13,32'd13})
                $fatal(1,"youngest writer lost");
            step();
        end
        if (mem_valid || wb_valid) $fatal(1,"producers did not drain");
        ex_hold = 0;
        send(32'h00130393); // addi x7,x6,1, consume and replace
        repeat (6) step();
        if (retired != 5 || id.rf.regs[6] !== 26 || id.rf.regs[7] !== 27)
            $fatal(1,"same-edge replacement");

        // A nonmatching load fills EX/MEM. EX remains valid but has no credit.
        restart();
        allow_rsp = 0;
        send(32'h01500293); // addi x5,x0,21, previous RF x5=13
        send(LW);
        send(DOUBLE_X5);
        step();
        commit_ready = 0;
        repeat (3) begin
            #1;
            if ({wb_valid,wb_fire,ex_valid,ex_ready,slots.load_wait} !== 5'b10100 ||
                executed.result !== 42) $fatal(1,"blocked WB producer");
            step();
        end
        commit_ready = 1;
        step();
        repeat (6) begin
            #1;
            if ({wb_valid,ex_valid,ex_ready} !== 3'b010 || executed.result !== 42)
                $fatal(1,"lost bypass while EX/MEM full");
            step();
        end
        allow_rsp = 1;
        repeat (6) step();
        if (retired != 4 || id.rf.regs[6] !== 42) $fatal(1,"downstream stall");

        // A newer load masks the older x2=9, even while its return is delayed.
        restart();
        adapter.ram.mem[0] = 32'h12345678;
        allow_rsp = 0;
        send(32'h00900113);
        send(LW);
        send(DOUBLE_X2);
        waiting_in_id(DOUBLE_X2);
        step();
        repeat (5) begin
            #1;
            if ({slots.id_load_wait,slots.idex_valid,ex_valid,execute_valid} !== 4'b1000 ||
                decoded.instr !== DOUBLE_X2 || decode_ready || fetch_ready)
                $fatal(1,"load shadow");
            step();
        end
        allow_rsp = 1;
        step();
        if (slots.id_load_wait || slots.load_wait || !ex_valid || executed.result !== 32'h2468acf0)
            $fatal(1,"first legal load bypass");
        repeat (5) step();
        if (retired != 4 || requests != 1 || id.rf.regs[3] !== 32'h2468acf0)
            $fatal(1,"load consumer");

        // WB x5 leaves during a load wait. Later WB x2 also leaves during ex_hold.
        restart();
        adapter.ram.mem[0] = 32'hdead0000;
        allow_rsp = 0;
        send(ADD);
        send(LW);
        send(MIX);
        step();
        repeat (5) step();
        if (!slots.id_load_wait || slots.idex_valid || wb_valid || decoded.rs1_data !== 7)
            $fatal(1,"lost independent source during load wait");
        ex_hold = 1;
        allow_rsp = 1;
        repeat (6) step();
        if (wb_valid || mem_valid || {operands.rs1_data,operands.rs2_data} !== {32'd7,32'hdead0000})
            $fatal(1,"split arrival");
        ex_hold = 0;
        repeat (5) step();
        if (retired != 4 || id.rf.regs[7] !== 32'hdead0007) $fatal(1,"mixed result");

        // Two different producers feed store base and data. Store uses an immediate ALU B.
        restart();
        send(32'h00408213); // addi x4,x1,4
        send(NEW_X5);
        send(RAW_STORE);
        step();
        allow_req = 0;
        repeat (6) step();
        allow_req = 1;
        repeat (6) step();
        if (retired != 4 || requests != 1 || writes != 1 || adapter.ram.mem[1] !== 13)
            $fatal(1,"store bypass");
        // Observe EX resolution only. The front end is external to this test.
        restart();
        send(32'h004002ef); // jal x5,+4 at PC 4, link = 8
        send(DOUBLE_X5);
        repeat (5) step();
        if (retired != 3 || id.rf.regs[6] !== 16) $fatal(1,"link bypass");

        restart();
        send(ADD);
        send(32'h00700313); // addi x6,x0,7
        send(BEQ);
        step();
        ex_hold = 1;
        repeat (4) begin
            #1;
            if (redirect_valid !== 0) $fatal(1,"early branch");
            step();
        end
        ex_hold = 0;
        #1;
        if ({redirect_valid,redirect_pc} !== {1'b1,32'd20}) $fatal(1,"branch compare");
        repeat (4) step();
        if (retired != 4) $fatal(1,"branch retirement");

        restart();
        send(32'h10100293); // addi x5,x0,257
        send(32'h00428367); // jalr x6,4(x5)
        step();
        #1;
        if ({redirect_valid,redirect_pc} !== {1'b1,32'h104}) $fatal(1,"JALR source");
        repeat (4) step();
        if (retired != 3 || id.rf.regs[6] !== 12) $fatal(1,"JALR link");
        $display("RAW: priority, load shadow, delayed operands, store, link, branch and JALR passed");
        restart();
        delayed_load(0,0,0);
        delayed_load(3,7,4);
        delayed_load(1,2,9);
        no_dependency(LW,32'h00200193,2);         // addi x3,x0,2
        no_dependency(LW,32'h002101b7,32'h00210000); // lui, both fields look like x2
        no_dependency(LW_ZERO,32'h000001b3,0);    // add x3,x0,x0

        // Store data must wait for the load despite immediate address selection.
        restart();
        send(LW);
        send(STORE_X2);
        waiting_in_id(STORE_X2);
        repeat (10) step();
        if (requests != 2 || writes != 1 || retired != 3 ||
            adapter.ram.mem[1] !== 32'h12345678) $fatal(1,"load/store dependency");

        // A younger EX ALU result overrides an older delayed load to x2.
        restart();
        allow_rsp = 0;
        send(LW);
        send(32'h00900113);
        send(DOUBLE_X2);
        repeat (4) begin
            #1;
            if ({slots.id_load_wait,decode_ready,ex_valid,ex_ready} !== 4'b0010)
                $fatal(1,"capacity stall mistaken for a load hazard");
            step();
        end
        allow_rsp = 1;
        repeat (7) step();
        if (retired != 4 || id.rf.regs[3] !== 18) $fatal(1,"youngest ALU producer");

        // A fault response must not authorize a dependent consumer.
        restart();
        send(32'h00002103); // lw x2,0(x0) outside DMEM
        send(DOUBLE_X2);
        waiting_in_id(DOUBLE_X2);
        step();
        waiting_in_id(DOUBLE_X2);
        step();
        if (!stop || ex_valid || id_valid || slots.id_load_wait) $fatal(1,"fault cancel");
        repeat (3) step();
        if (!fault_info.fault || fault_info.fault_cause !== LOAD_ACCESS ||
            retired != 1 || requests != 0 || rf_writes != 1) $fatal(1,"fault side effect");

        // The access still faults when rd=x0, without creating a RAW stall.
        restart();
        send(32'h00002003);
        send(32'h000001b3);
        #1;
        if (slots.id_load_wait || !decode_ready) $fatal(1,"x0 false dependency");
        repeat (6) step();
        if (!fault_info.fault || fault_info.fault_cause !== LOAD_ACCESS ||
            retired != 1 || requests != 0 || rf_writes != 1) $fatal(1,"x0 fault lost");
        $display("ID: transfer timing, source masks, x0, store, shadow and faults passed");
        restart();
        // Repeat the original independent traffic regression.
        expected_req = 0;
        expected_wr = 0;
        while (accepted < 257) begin
            seed = {seed[30:0],seed[31]^seed[21]^seed[1]^seed[0]};
            commit_ready = seed[0];
            allow_req = seed[1];
            allow_rsp = seed[2];
            ex_hold = &seed[4:3];
            id_hold = &seed[6:5];
            if (!fetch_valid && seed[7]) begin
                fetch_valid = 1;
                case (seed[9:8])
                    0: begin
                        fetch_instr = SW;
                        expected_req++;
                        expected_wr++;
                    end
                    1: begin
                        fetch_instr = LW;
                        expected_req++;
                    end
                    default: fetch_instr = ADD;
                endcase
            end
            i = accepted;
            step();
            if (accepted != i) fetch_valid = 0;
            if (stop) $fatal(1,"unexpected fault");
        end
        commit_ready = 1;
        allow_req = 1;
        allow_rsp = 1;
        id_hold = 0;
        ex_hold = 0;
        repeat (16) step();
        if (retired != 257 || writes != expected_wr || requests != expected_req ||
            rf_writes != 257-expected_wr || stalls < 20 || stopped_cases != 6 ||
            {id_valid,ex_valid,mem_valid,wb_valid,ram_valid,stop} !== 0)
            $fatal(1,"drain %d %d %d %d",retired,writes,requests,stalls);
        $display("PASS: pipeline_control stop and drain %0d collisions, %0d retired, %0d requests, %0d writes, %0d stalls",
                 stopped_cases,retired,requests,writes,stalls);
        $finish;
    end
endmodule
