`timescale 1ns/1ps

module rv32im_regression_tb;
    import control_pkg::*;
    logic clk = 0, rst_n = 0;
    fault_t fault_info, stopped;
    debug_t debug_info;
    retire_t retire;
    rv32im_multicycle_system #(.ENABLE_M(1'b1)) dut (.*);
    always #5 clk = ~clk;

    integer images, trace_fd, counts, cases, id, words, index, cycles, order_count;
    integer entries, slot, old_words, elapsed, lane;
    logic [31:0] word, read_data, write_data;
    logic pending;
    wire [3:0] rmask = retire.retire_mem_rmask;
    wire [3:0] wmask = retire.retire_mem_wstrb;
    wire [31:0] rdata = retire.retire_mem_rdata;
    wire [31:0] wdata = retire.retire_mem_wdata;
    `include "rv32im_checks.svh"

    task automatic reset_edge;
        begin
            rst_n = 0;
            @(posedge clk);
            quiet();
            @(negedge clk);
            if ({fault_info,phase_id,retire.retire_order,dut.core.mdu_busy,dut.core.mdu_done,
                 dut.core.pc} !== 0) $fatal(1,"case %0d reset failed",id);
            order_count = 0;
            pending = 0;
            last_phase = -1;
            cycles = 0;
            rst_n = 1;
        end
    endtask

    // Cancel before the store edge or while a division is running. Keep a
    // sentinel in memory and in x3 across the restart (the RF has no reset).
    task automatic cancel(input logic [4:0] target);
        integer n;
        begin
            dut.imem.mem[0] = 32'h000100b7; // lui x1,0x10
            dut.imem.mem[1] = 32'h00300113; // addi x2,x0,3
            dut.imem.mem[2] = 32'h02a00193; // addi x3,x0,42
            dut.imem.mem[3] = target == S_MEM_WR ? 32'h0020a023 : 32'h0220c1b3;
            dut.dmem.mem[0] = 32'hfeed0042;
            reset_edge();
            for (n=0; phase_id != target && n<30; n++) begin
                @(posedge clk);
                if (retire.retire_valid) order_count++;
                @(negedge clk);
            end
            if (phase_id !== target || order_count != 3) $fatal(1,"Missed cancellation");
            if (target == S_MDU_WAIT) begin
                repeat (15) begin
                    @(posedge clk);
                    if (!dut.core.mdu_busy || retire.retire_valid) $fatal(1,"not waiting");
                    @(negedge clk);
                end
            end else if (dut.dmem_wstrb !== 4'hf) $fatal(1,"not storing");
            dut.imem.mem[0] = 32'h00100073;
            reset_edge();
            repeat (42) begin
                @(posedge clk);
                if ({retire.retire_valid,dut.core.ctrl.reg_write,dut.core.mdu_done,
                     dut.core.mdu_busy,dut.core.ctrl.mdu_result_write,dut.dmem_en} !== 0 ||
                    dut.dmem.mem[0] !== 32'hfeed0042 || dut.core.dp.rf.regs[3] !== 42)
                    $fatal(1,"post-reset effect from %d",target);
                @(negedge clk);
            end
            if (fault_info.fault_cause !== EBREAK) $fatal(1,"reset recovery");
            $display("CANCEL state=%0d no late effects",target);
        end
    endtask

    initial begin
        id = -1;
        for (index=0; index<400; index++) hits[index] = 0;
        images = $fopen("images.txt","r");
        trace_fd = $fopen("trace.txt","w");
        counts = $fopen("edges.txt","w");
        if (!images || !trace_fd || !counts || $fscanf(images,"%d",cases) != 1 || cases < 1)
            $fatal(1,"invalid images");
        @(negedge clk);
        cancel(S_MEM_WR);
        cancel(S_MDU_WAIT);
        old_words = 8192;
        for (id=0; id<cases; id++) begin
            rst_n = 0;
            if ($fscanf(images,"%d",words) != 1 || words < 1 || words > 8192) $fatal(1,"image length");
            for (index=0; index<words; index++) begin
                if ($fscanf(images,"%h",word) != 1) $fatal(1,"short image");
                dut.imem.mem[index] = word;
            end
            for (index=words; index<old_words; index++) dut.imem.mem[index] = 0;
            old_words = words;
            for (index=0; index<8192; index++) dut.dmem.mem[index] = 0;
            if ($fscanf(images,"%d",entries) != 1 || entries<0 || entries>8192) $fatal(1,"data length");
            for (index=0; index<entries; index++) begin
                if ($fscanf(images,"%d %h",slot,word) != 2 || slot<0 || slot>=8192) $fatal(1,"bad data");
                dut.dmem.mem[slot] = word;
            end
            reset_edge();
            elapsed = 0;
            while (!fault_info.fault) begin
                @(posedge clk);
                cycles++;
                elapsed++;
                if (cycles > 39 || elapsed > 100000)
                    $fatal(1,"timeout case %0d pc=%h order=%d",id,dut.core.pc,order_count);
                monitor();
                if (retire.retire_valid) begin
                    read_data = 0;
                    write_data = 0;
                    for (lane=0; lane<4; lane++) begin
                        if (rmask[lane])
                            read_data[8*lane+:8] = rdata[8*lane+:8];
                        if (wmask[lane])
                            write_data[8*lane+:8] = wdata[8*lane+:8];
                    end
                    $fdisplay(trace_fd,"%0d %0d %h %h %h %h %h %h %h %h %h %h %h %h",
                        id,cycles,retire.retire_order,retire.retire_pc,retire.retire_instr,
                        retire.retire_next_pc,retire.retire_rd_we,retire.retire_rd_addr,
                        retire.retire_rd_data,(|retire.retire_mem_rmask || store) ? retire.retire_mem_addr : 32'b0,
                        retire.retire_mem_rmask,retire.retire_mem_wstrb,read_data,write_data);
                    order_count++;
                    cycles = 0;
                end
                @(negedge clk);
            end
            stopped = fault_info;
            repeat (4) begin
                @(posedge clk);
                monitor();
                if (phase_id !== S_FAULT || fault_info !== stopped || pending)
                    $fatal(1,"case %0d unstable FAULT",id);
                @(negedge clk);
            end
            $fdisplay(trace_fd,"%0d %0d halt %h %h %h %h %h %h",id,cycles,order_count,
                 stopped.fault_cause,stopped.fault_pc,stopped.fault_instr,
                 stopped.fault_addr,stopped.fault_instr_valid);
            for (index=0; index<8192; index++)
                if (dut.dmem.mem[index] !== 0) $fdisplay(trace_fd,"data %h %h",index,dut.dmem.mem[index]);
            $fdisplay(trace_fd,"end");
        end
        for (index=0; index<400; index++)
            if (hits[index]) $fdisplay(counts,"%0d %0d %0d",index/20,index%20,hits[index]);
        $fclose(trace_fd);
        $fclose(images);
        $fclose(counts);
        $display("PASS: RV32IM cycle monitor");
        $finish;
    end
endmodule
