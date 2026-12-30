`timescale 1ns/1ps

module rv32im_integration_tb;
    import control_pkg::*;
    logic clk = 0, rst_n = 0;
    fault_t fault_info;
    debug_t debug_info;
    retire_t retire;
    rv32im_multicycle_system #(
        .ENABLE_M(1'b1), .IMEM_INIT_FILE("smoke_imem.hex"),
        .DMEM_INIT_FILE("smoke_dmem.hex")
    ) dut (.*);
    always #5 clk = ~clk;

    logic [31:0] image [0:8191];
    logic [7:0] seen;
    integer commits, cycles, starts, captures, multiplies, divides, exceptions;

    task automatic restart;
        begin
            rst_n = 0;
            @(posedge clk);
            if ({dut.imem_en,dut.dmem_en,dut.core.ctrl.mdu_start,dut.core.ctrl.mdu_result_write,
                 dut.core.ctrl.reg_write,retire.retire_valid} !== 0) $fatal(1,"reset side effect");
            #1;
            if ({dut.core.mdu_busy,dut.core.mdu_done,retire.retire_order,fault_info,
                 debug_info.debug_state,debug_info.debug_pc} !== 0) $fatal(1,"reset state");
            rst_n = 1;
            commits = 0;
            cycles = 0;
            starts = 0;
            captures = 0;
            multiplies = 0;
            divides = 0;
            exceptions = 0;
            seen = 0;
        end
    endtask

    // Read the grants just before nonblocking assignments take effect.
    task automatic issue(input integer length, input logic [4:0] rd,
                         input logic [31:0] expected);
        logic [31:0] pc, word, saved_a, saved_b, saved_q, raw;
        logic is_m, launch, capture, wb, running;
        integer phase, waits;
        begin
            pc = commits * 4;
            word = image[commits];
            is_m = {word[31:25],word[6:0]} == {7'b0000001,7'b0110011};
            waits = 0;
            raw = rd == 0 ? -12 : expected; // The only discarded product is -4 * 3.
            if ((length != 5) !== is_m || word[11:7] !== rd)
                $fatal(1,"Unexpected instruction %h at %h",word,pc);
            for (phase=1; phase<=length; phase++) begin
                @(posedge clk);
                cycles++;
                launch = is_m && phase == 4;
                capture = is_m && phase == length-1;
                running = is_m && phase > 4 && phase < length-1;
                wb = phase == length;
                if (fault_info !== 0 || dut.imem_en !== (phase == 1) ||
                    {dut.dmem_en,dut.dmem_wstrb,retire.retire_mem_rmask,retire.retire_mem_wstrb} !== 0 ||
                    retire.retire_order !== commits || retire.retire_valid !== wb ||
                    dut.core.ctrl.reg_write !== (wb && rd != 0) ||
                    {dut.core.ctrl.mdu_start,dut.core.mdu_busy,dut.core.mdu_done,
                     dut.core.ctrl.mdu_result_write} !== {launch,running,capture,capture})
                    $fatal(1,"PC=%h phase=%0d state=%d unexpected handshake or effect",pc,phase,dut.core.state);
                if (launch) begin
                    starts++;
                    seen[word[14:12]] = 1;
                    saved_a = dut.core.a;
                    saved_b = dut.core.b;
                    saved_q = dut.core.dp.mdu_result_q;
                    if (dut.core.state !== S_MDU_START || dut.core.ctrl.mdu_op !== word[14:12] ||
                        {dut.core.gen_m.mdu.div_start,dut.core.gen_m.mdu.mul_start} !==
                        {word[14],!word[14]}) $fatal(1,"dispatch PC=%h",pc);
                end
                if (running || capture) begin
                    waits++;
                    if (dut.core.state !== S_MDU_WAIT ||
                        {dut.core.instr,dut.core.a,dut.core.b,dut.core.dp.mdu_result_q} !==
                        {word,saved_a,saved_b,saved_q}) $fatal(1,"WAIT drift PC=%h",pc);
                end
                if (capture) begin
                    captures++;
                    if (dut.core.mdu_result !== raw) $fatal(1,"capture PC=%h result=%h expected=%h",pc,dut.core.mdu_result,raw);
                end
                if (wb) begin
                    if ({retire.retire_pc,retire.retire_instr,retire.retire_next_pc} !==
                        {pc,word,pc+32'd4} ||
                        {retire.retire_rd_we,retire.retire_rd_addr,retire.retire_rd_data} !==
                        {rd != 0,rd,expected}) $fatal(1,"PC=%h writeback x%0d=%h expected x%0d=%h",
                        pc,retire.retire_rd_addr,retire.retire_rd_data,rd,expected);
                    if (is_m) begin
                        if (dut.core.state !== S_WB_MDU || dut.core.dp.mdu_result_q !== raw ||
                            waits != length-5) $fatal(1,"MDU writeback PC=%h",pc);
                        case (length)
                            10: multiplies++;
                            39: divides++;
                            6: exceptions++;
                            default: $fatal(1,"Bad M latency");
                        endcase
                        $display("M pc=%h op=%b waits=%0d cycles=%0d result=%h",pc,word[14:12],waits,phase,raw);
                    end
                    commits++;
                end
                #1;
            end
        end
    endtask

    task automatic prefix;
        begin
            issue(5,1,-13);
            issue(5,2,3);
            issue(5,3,-1);
            issue(5,4,32'h80000000);
        end
    endtask

    initial begin
        $readmemh("smoke_imem.hex",image);
        restart();
        prefix();
        issue(10,5,-39);
        repeat (18) begin
            @(posedge clk);
            if (retire.retire_valid !== 0 || dut.core.ctrl.reg_write !== 0)
                $fatal(1,"Premature writeback");
            #1;
        end
        if (dut.core.state !== S_MDU_WAIT || dut.core.mdu_busy !== 1) $fatal(1,"Missed division");
        restart(); // Abort the in-flight DIV and immediately run from RESET_PC.
        prefix();
        issue(10,5,-39);
        issue(39,6,-13);
        issue(10,7,0);
        issue(10,8,-13);
        issue(10,9,-14);
        issue(39,10,32'h55555551);
        issue(39,11,-1);
        issue(39,12,32'h7ffffff3);
        issue(6,13,-1);
        issue(6,14,-1);
        issue(6,15,-13);
        issue(6,16,-13);
        issue(6,17,32'h80000000);
        issue(6,18,0);
        issue(39,19,-4);
        issue(10,0,0);
        issue(5,20,-5);
        repeat (3) begin
            @(posedge clk);
            if ({retire.retire_valid,dut.core.ctrl.reg_write,dut.core.ctrl.mdu_start,dut.dmem_en} !== 0)
                $fatal(1,"EBREAK effect");
            #1;
        end
        if (fault_info !== {1'b1,EBREAK,32'h54,32'h00100073,32'b0,1'b1} ||
            commits != 21 || cycles != 306 || seen !== 8'hff || starts != 16 || captures != 16 ||
            multiplies != 5 || divides != 5 || exceptions != 6)
            $fatal(1,"Incomplete coverage cycles=%0d commits=%0d fault=%h",cycles,commits,fault_info);
        repeat (40) begin
            @(posedge clk);
            if ({retire.retire_valid,dut.core.ctrl.reg_write,dut.core.mdu_done,dut.core.mdu_busy,
                 dut.core.ctrl.mdu_start,dut.core.ctrl.mdu_result_write,dut.imem_en,dut.dmem_en} !== 0 ||
                retire.retire_order !== 21 || dut.core.state !== S_FAULT) $fatal(1,"Late side effect");
        end
        $display("PASS: RV32IM System 21 commits, 306 cycles, 16 M instructions, EBREAK");
        $finish;
    end
    initial #6000 $fatal(1,"System timeout");
endmodule
