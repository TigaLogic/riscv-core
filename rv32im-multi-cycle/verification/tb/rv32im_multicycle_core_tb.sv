`timescale 1ns/1ps

// Core-only bus guard tests. Supply instructions only on accepted fetch edges.
module rv32im_multicycle_core_tb;
    import control_pkg::*;

    logic clk = 0, rst_n = 0;
    logic [31:0] word, imem_rdata;
    wire imem_en, dmem_en;
    wire [31:0] imem_addr, dmem_addr, dmem_wdata;
    wire [3:0] dmem_wstrb;
    fault_t fault_info, stopped;
    debug_t debug_info;
    retire_t retire;
    integer stores = 0, faults = 0;

    // The data window ends at exactly 2^32. Truncating its exclusive end
    // would reject the final byte or incorrectly permit zero-based aliases.
    rv32im_multicycle_core #(
        .IMEM_ADDR_WIDTH(3), .DMEM_ADDR_WIDTH(2), .DMEM_BASE(32'hfffffff0)
    ) dut (
        .clk(clk), .rst_n(rst_n), .imem_en(imem_en), .imem_addr(imem_addr),
        .imem_rdata(imem_rdata), .dmem_en(dmem_en), .dmem_addr(dmem_addr),
        .dmem_wdata(dmem_wdata), .dmem_wstrb(dmem_wstrb), .dmem_rdata(32'h80010203),
        .fault_info(fault_info), .debug_info(debug_info), .retire(retire)
    );

    always @(posedge clk) begin
        if (imem_en) imem_rdata <= word;
        if (dmem_en && |dmem_wstrb) stores++;
    end

    always #5 clk = ~clk;
    task automatic tick;
        begin
            @(posedge clk);
            #1; // Advance beyond synchronous state and memory updates.
        end
    endtask

    task automatic quiet;
        if ({imem_en,dmem_en,dmem_wstrb,retire.retire_valid,retire.retire_rd_we,
             dut.ctrl.reg_write,dut.ctrl.mdu_start} !== 0)
            $fatal(1, "Unexpected effects state=%d word=%h",debug_info.debug_state,word);
    endtask

    task automatic restart;
        begin
            rst_n = 0;
            #1;
            quiet();
            tick();
            if (fault_info !== 0 || retire.retire_order !== 0 ||
                debug_info.debug_pc !== 0 || debug_info.debug_state !== S_IF_REQ)
                $fatal(1, "Reset did not clear Core");
            rst_n = 1;
            #1;
        end
    endtask

    task automatic decode_word(input logic [31:0] address, code);
        begin
            word = code;
            if (imem_en !== 1 || imem_addr !== address) $fatal(1, "Fetch at %h",address);
            tick();
            quiet();
            tick();
            if (debug_info.debug_state !== S_ID || debug_info.debug_instr !== code ||
                debug_info.debug_instr_pc !== address || debug_info.debug_pc !== address+4)
                $fatal(1, "Capture %h at %h",code,address);
        end
    endtask

    task automatic halt(input fault_cause_t cause, input logic [31:0] origin, addr,
                        input bit valid);
        integer old_stores;
        begin
            old_stores = stores;
            quiet();
            if (fault_info.fault !== 0 || dut.ctrl.pc_write !== 0 || dut.ctrl.aluout_write !== 0)
                $fatal(1, "First fault not suppressed");
            tick();
            if (fault_info !== {1'b1,cause,origin,valid ? word : 32'b0,addr,valid} ||
                debug_info.debug_state !== S_FAULT)
                $fatal(1, "word=%h cause=%d pc=%h addr=%h got=%h",word,cause,origin,addr,fault_info);
            stopped = fault_info;
            repeat (2) begin
                quiet();
                tick();
                if (fault_info !== stopped || stores != old_stores) $fatal(1, "Fault not sticky");
            end
            faults++;
        end
    endtask

    task automatic bad_mem(input logic [31:0] code, input fault_cause_t cause,
                           input logic [31:0] addr);
        begin
            restart();
            decode_word(0,code);
            tick();
            if (debug_info.debug_state !== S_EX_MEM) $fatal(1,"Expected EX_MEM");
            halt(cause,0,addr,1);
        end
    endtask

    task automatic reach_store;
        begin
            restart();
            decode_word(0,32'hfe002e23); // SW x0,-4(x0)
            tick();
            tick();
            if (debug_info.debug_state !== S_MEM_WR || dmem_en !== 1 ||
                dmem_addr !== 32'hffff_fffc || dmem_wstrb !== 4'hf ||
                dmem_wdata !== 0 || retire.retire_valid !== 1)
                $fatal(1, "Valid end-of-address-space store");
        end
    endtask

    initial begin
        // All eight funct3 encodings must fault before dispatch with M disabled.
        for (integer f3 = 0; f3 < 8; f3++) begin
            restart();
            decode_word(0,{7'b0000001,5'd2,5'd1,f3[2:0],5'd3,7'b0110011});
            halt(ILLEGAL_INSTR,0,0,1);
        end
        bad_mem(32'h00002023, STORE_ACCESS, 0);        // SW x0,0(x0)
        bad_mem(32'h00002083, LOAD_ACCESS, 0);         // LW x1,0(x0)
        bad_mem(32'hfe002fa3, STORE_MISALIGNED, 32'hffffffff);
        bad_mem(32'hfff02083, LOAD_MISALIGNED, 32'hffffffff);

        restart();
        decode_word(0,32'h003002e7); // JALR x5,3(x0): masked target 2
        tick();
        halt(INSTR_MISALIGNED,0,2,1);

        restart();
        decode_word(0,32'h020000ef); // JAL x1,+32: link commits before fetch failure
        tick();
        tick();
        if ({retire.retire_valid,retire.retire_rd_we,retire.retire_rd_addr,
             retire.retire_rd_data,retire.retire_next_pc} !== {1'b1,1'b1,5'd1,32'd4,32'd32})
            $fatal(1, "Missing valid link");
        tick();
        halt(INSTR_ACCESS,32,32,0);
        if (retire.retire_order !== 64'd1) $fatal(1, "Fault affected order");

        reach_store();
        restart(); // reset suppresses the write even before the store edge
        if (stores != 0) $fatal(1, "Canceled store escaped");
        reach_store();
        tick();
        if (stores != 1) $fatal(1, "Expected exactly one store");
        decode_word(4,32'h00002023); // zero must not alias 0xfffffff0
        tick();
        halt(STORE_ACCESS,4,0,1);

        restart();
        decode_word(0,32'hfff04083); // LBU x1,-1(x0)
        tick();
        tick();
        if (dmem_en !== 1 || dmem_addr !== 32'hffffffff || dmem_wstrb !== 0)
            $fatal(1, "Final byte request");
        tick();
        tick();
        if (retire.retire_valid !== 1 || retire.retire_rd_data !== 32'h80 ||
            retire.retire_mem_rmask !== 4'h8 || retire.retire_order !== 0)
            $fatal(1, "Final byte extraction");
        restart(); // suppress pending WB
        if (faults != 15 || stores != 1) $fatal(1,"Incomplete guard coverage");
        $display("PASS: RV32I Core side-effect guards");
        $finish;
    end
    initial #2500 $fatal(1, "Core timeout");
endmodule
