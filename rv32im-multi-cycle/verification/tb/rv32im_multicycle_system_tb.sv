`timescale 1ns/1ps

// Step 07: literal architectural expectations for verification/programs/step07_smoke.S.
module rv32im_multicycle_system_tb;
    import control_pkg::*;

    logic clk = 0, rst_n = 0;
    fault_t fault_info, stopped;
    debug_t debug_info;
    retire_t retire;
    logic [31:0] image [0:8191];
    integer commits = 0, edges = 0, reads = 0, writes = 0, requests = 0;

    rv32im_multicycle_system #(
        .IMEM_INIT_FILE("smoke_imem.hex"), .DMEM_INIT_FILE("smoke_dmem.hex")
    ) dut (.*);

    always #5 clk = ~clk;
    task automatic tick;
        begin
            @(posedge clk);
            if (rst_n) begin
                edges++;
                if (dut.imem_en) requests++;
                if (dut.dmem_en) begin
                    if (|dut.dmem_wstrb) writes++;
                    else reads++;
                end
            end
            #1;
        end
    endtask

    // The 3/5/7-cycle schedule is checked at the committing edge, before NBA.
    task automatic issue(input logic [31:0] origin, dest, input integer cycles,
                         input logic [4:0] rd, input logic [31:0] result,
                         input logic [31:0] addr, input logic [3:0] rm, wm,
                         input logic [31:0] raw);
        logic read_req, store_req;
        begin
            for (integer phase = 1; phase <= cycles; phase++) begin
                #1;
                read_req = (rm != 0 && phase == 5);
                store_req = (wm != 0 && phase == 5);
                if (dut.core.ctrl.reg_write !== (phase == cycles && rd != 0) ||
                    dut.core.ctrl.mdu_start !== 0)
                    $fatal(1, "Unexpected RF or MDU grant at %h phase=%0d",origin,phase);
                if (fault_info.fault !== 0 || dut.imem_en !== (phase == 1) ||
                    dut.dmem_en !== (read_req || store_req) ||
                    dut.dmem_wstrb !== (store_req ? wm : 4'b0) ||
                    retire.retire_valid !== (phase == cycles) ||
                    retire.retire_order !== commits)
                    $fatal(1, "Bus/commit error pc=%h phase=%0d state=%0d fault=%h",origin,phase,debug_info.debug_state,fault_info);
                if (phase == 1 && (dut.imem_addr !== origin || debug_info.debug_state !== S_IF_REQ))
                    $fatal(1, "Fetch PC expected=%h actual=%h",origin,dut.imem_addr);
                if (phase == 2 && debug_info.debug_state !== S_IF_CAPTURE)
                    $fatal(1, "Missing IF capture");
                if (phase == 3 && (debug_info.debug_state !== S_ID || debug_info.debug_instr !== image[origin>>2]))
                    $fatal(1, "IR capture at %h",origin);
                if (read_req || store_req) begin
                    if (dut.dmem_addr !== addr || (store_req && dut.dmem_wdata !== raw))
                        $fatal(1, "DMEM request at %h addr=%h data=%h",origin,dut.dmem_addr,dut.dmem_wdata);
                end
                if (phase == cycles) begin
                    if ({retire.retire_pc, retire.retire_instr, retire.retire_next_pc} !==
                        {origin, image[origin>>2], dest})
                        $fatal(1, "Commit PC=%h instr=%h next=%h expected=%h/%h/%h",
                               retire.retire_pc,retire.retire_instr,retire.retire_next_pc,origin,image[origin>>2],dest);
                    if ({retire.retire_rd_we,retire.retire_rd_addr,retire.retire_rd_data} !==
                        {rd != 0,rd,result})
                        $fatal(1, "pc=%h expected x%0d=%h got x%0d=%h",origin,rd,result,
                               retire.retire_rd_addr,retire.retire_rd_data);
                    if ({retire.retire_mem_rmask,retire.retire_mem_wstrb} !== {rm,wm} ||
                        ((rm != 0 || wm != 0) && retire.retire_mem_addr !== addr) ||
                        (rm != 0 && retire.retire_mem_rdata !== raw) ||
                        (wm != 0 && retire.retire_mem_wdata !== raw))
                        $fatal(1, "Commit memory payload at %h: %h",origin,retire);
                    $display("COMMIT %0d pc=%h instr=%h next=%h cycles=%0d",commits,origin,image[origin>>2],dest,cycles);
                    commits++;
                end
                tick();
            end
            if (debug_info.debug_pc !== dest || debug_info.debug_state !== S_IF_REQ)
                $fatal(1, "Wrong PC after %h",origin);
        end
    endtask

    localparam logic [31:0] RAW = 32'h80ff7f01;
    initial begin
        $readmemh("smoke_imem.hex",image);
        repeat (2) tick();
        if (fault_info !== '0 || debug_info.debug_pc !== 0) $fatal(1, "System reset");
        rst_n = 1;
        // PC, next PC, inclusive latency, rd, value, byte address, read mask, write mask, raw word
        issue('h00,'h04,5, 1,'h10000,0,0,0,0);
        issue('h04,'h08,5, 2,'h1004,0,0,0,0);
        issue('h08,'h0c,5, 3,'hffffffff,0,0,0,0);
        issue('h0c,'h10,5, 4,'h1003,0,0,0,0);
        issue('h10,'h14,7, 5,RAW,        'h10000,15,0,RAW);
        issue('h14,'h18,7, 6,'hffffff80, 'h10003, 8,0,RAW);
        issue('h18,'h1c,7, 7,'hff,       'h10002, 4,0,RAW);
        issue('h1c,'h20,7, 8,'hffff80ff, 'h10002,12,0,RAW);
        issue('h20,'h24,7, 9,'h80ff,     'h10002,12,0,RAW);
        issue('h24,'h28,5, 0,0,'h10004,0,15,RAW);
        issue('h28,'h2c,5, 0,0,'h10005,0, 2,'h00000300);
        issue('h2c,'h30,5, 0,0,'h10006,0,12,'h10040000);
        issue('h30,'h34,7,10,'h10040301,'h10004,15,0,'h10040301);
        issue('h34,'h38,5, 0,0,0,0,0,0);
        issue('h38,'h40,5, 0,0,0,0,0,0);
        issue('h40,'h4c,5,11,'h44,0,0,0,0);
        issue('h4c,'h44,5,12,'h50,0,0,0,0);
        issue('h44,'h48,3, 0,0,0,0,0,0);
        issue('h48,'h50,5, 0,0,0,0,0,0);
        issue('h50,'h54,5, 0,0,0,0,0,0);
        issue('h54,'h58,5,13,'h18000,0,0,0,0);
        issue('h58,'h5c,7,14,'h89,'h17fff,8,0,'h89abcd80);
        issue('h5c,'h60,7,15,'h89abcd80,'h17ffc,15,0,'h89abcd80);
        if (commits != 23 || edges != 129 || reads != 8 || writes != 3 || requests != 23)
            $fatal(1, "Totals commits=%0d edges=%0d reads=%0d stores=%0d requests=%0d",commits,edges,reads,writes,requests);
        repeat (3) begin
            if (retire.retire_valid !== 0 || dut.core.ctrl.reg_write !== 0 || dut.dmem_en !== 0 || dut.dmem_wstrb !== 0)
                $fatal(1,"Unexpected EBREAK side effect");
            tick();
        end
        if (fault_info !== {1'b1,EBREAK,32'h60,32'h00100073,32'b0,1'b1} ||
            debug_info.debug_state !== S_FAULT || requests != 24)
            $fatal(1, "Incorrect stop metadata %h",fault_info);
        stopped = fault_info;
        repeat (4) begin
            tick();
            if (fault_info !== stopped || {retire.retire_valid,dut.imem_en,dut.dmem_en,dut.dmem_wstrb} !== 0 ||
                retire.retire_order !== 64'd23) $fatal(1, "Halt drift");
        end
        $display("PASS: RV32I System 23 commits, 129 cycles, 8 loads, 3 stores, EBREAK");
        $finish;
    end
    initial #5000 $fatal(1,"System timeout");
endmodule
