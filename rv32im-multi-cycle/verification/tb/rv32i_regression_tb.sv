`timescale 1ns/1ps

module rv32i_regression_tb;
    import control_pkg::*;
    logic clk = 0, rst_n = 0;
    fault_t fault_info, stopped;
    debug_t debug_info;
    retire_t retire;
    rv32im_multicycle_system dut (.*);
    // Normal control transfers reject bit 1 before a fetch. Exercise the
    // independent fetch alignment guard with a misaligned reset vector.
    fault_t boot_fault;
    retire_t boot_retire;
    rv32im_multicycle_system #(.RESET_PC(2)) boot (
        .clk(clk), .rst_n(rst_n), .fault_info(boot_fault), .debug_info(), .retire(boot_retire)
    );
    always @(posedge clk) begin
        if ({boot.imem_en,boot.dmem_en,boot_retire.retire_valid} !== 0)
            $fatal(1,"Misaligned reset vector escaped");
        if (rst_n && boot.core.state == S_FAULT &&
            boot_fault !== {1'b1,INSTR_MISALIGNED,32'd2,32'd0,32'd2,1'b0})
            $fatal(1,"Incorrect fetch fault");
    end

    always #5 clk = ~clk;

    integer images, trace_fd, cases, id, words, index, cycles, order_count, holds;
    logic [31:0] code, first_word;
    logic [31:0] read_addr;
    logic pending;
    wire [4:0] phase_id = debug_info.debug_state;
    wire store = dut.dmem_en && |dut.dmem_wstrb;

    task automatic quiet;
        if ({dut.imem_en,dut.dmem_en,dut.dmem_wstrb,retire.retire_valid,
             retire.retire_rd_we,dut.core.ctrl.reg_write,dut.core.ctrl.pc_write,
             dut.core.ctrl.mdu_start,dut.core.ctrl.ir_write,dut.core.ctrl.aluout_write} !== 0)
            $fatal(1,"case %d unexpected effect state %d",id,phase_id);
    endtask

    initial begin
        images = $fopen("images.txt","r");
        trace_fd = $fopen("trace.txt","w");
        if (!images || !trace_fd || $fscanf(images,"%d",cases) != 1 || cases < 1)
            $fatal(1,"Invalid regression input");
        for (id=0; id<cases; id++) begin
            @(negedge clk);
            rst_n = 0;
            if ($fscanf(images,"%d",words) != 1 || words < 1 || words > 8192)
                $fatal(1,"Invalid image size");
            for (index=0; index<words; index++) begin
                if ($fscanf(images,"%h",code) != 1) $fatal(1,"Short image");
                dut.imem.mem[index] = code;
            end
            // Poison unused fetches with an illegal word. Clear only data
            // locations used by the programs and their potential aliases.
            for (index=words; index<8192; index++) dut.imem.mem[index] = 0;
            dut.dmem.mem[0] = 32'h80ff7f01;
            dut.dmem.mem[8191] = 32'h12345678;
            @(posedge clk);
            quiet();
            @(negedge clk);
            if ({fault_info,phase_id,retire.retire_order} !== 0) $fatal(1,"reset");
            rst_n = 1;
            order_count = 0;
            cycles = 0;
            pending = 0;
            while (!fault_info.fault) begin
                @(posedge clk);
                cycles++;
                if (cycles > 10000 || ^{phase_id,retire.retire_valid,dut.imem_en,
                    dut.dmem_en,dut.dmem_wstrb,dut.core.ctrl.reg_write} === 1'bx)
                    $fatal(1,"timeout or unknown control case %d",id);
                if (retire.retire_order !== order_count || dut.core.ctrl.mdu_start !== 0 ||
                    dut.imem_en !== (phase_id == S_IF_REQ && dut.core.fault_event == NONE) ||
                    dut.dmem_en !== (phase_id == S_MEM_RD_REQ || phase_id == S_MEM_WR) ||
                    store !== (phase_id == S_MEM_WR && retire.retire_valid) ||
                    dut.dmem_wstrb !== retire.retire_mem_wstrb ||
                    dut.core.ctrl.reg_write !== retire.retire_rd_we ||
                    (retire.retire_rd_we && (!retire.retire_valid || retire.retire_rd_addr == 0)))
                    $fatal(1,"bus/order violation case %d cycle %d",id,cycles);
                if (dut.core.fault_event != NONE) quiet();
                if (phase_id == S_MEM_RD_REQ) begin
                    read_addr = dut.dmem_addr;
                    pending = 1;
                end
                if (retire.retire_valid) begin
                    if (pending !== (|retire.retire_mem_rmask) ||
                        (pending && read_addr !== retire.retire_mem_addr) ||
                        (store && {dut.dmem_addr,dut.dmem_wdata} !==
                            {retire.retire_mem_addr,retire.retire_mem_wdata}))
                        $fatal(1,"memory event mismatch");
                    $fdisplay(trace_fd,"%0d %0d %h %h %h %h %h %h %h %h %h %h %h %h",
                        id,cycles,retire.retire_order,retire.retire_pc,retire.retire_instr,
                        retire.retire_next_pc,retire.retire_rd_we,retire.retire_rd_addr,
                        retire.retire_rd_data,retire.retire_mem_addr,retire.retire_mem_rmask,
                        retire.retire_mem_wstrb,retire.retire_mem_rdata,retire.retire_mem_wdata);
                    order_count++;
                    pending = 0;
                    cycles = 0;
                end
                @(negedge clk);
            end
            stopped = fault_info;
            first_word = dut.dmem.mem[0];
            for (holds=0; holds<4; holds++) begin
                @(posedge clk);
                quiet();
                if (boot.core.state !== S_FAULT || phase_id !== S_FAULT || fault_info !== stopped ||
                    retire.retire_order !== order_count || dut.dmem.mem[0] !== first_word || pending)
                    $fatal(1,"unstable halt case %d",id);
                @(negedge clk);
            end
            $fdisplay(trace_fd,"%0d %0d halt %h %h %h %h %h %h %h",id,cycles,
                stopped.fault_cause,stopped.fault_pc,stopped.fault_instr,
                stopped.fault_addr,stopped.fault_instr_valid,first_word,dut.dmem.mem[8191]);
        end
        $fclose(trace_fd);
        $fclose(images);
        $display("PASS: RV32I retirement monitor");
        $finish;
    end
endmodule
