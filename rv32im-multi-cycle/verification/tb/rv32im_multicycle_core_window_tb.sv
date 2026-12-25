`timescale 1ns/1ps

// Drive addresses through the real Core and compare its DMEM window decision
// with the original 33-bit lower-bound and exclusive-end comparison.
module window_checker #(
    parameter logic [31:0] BASE = 32'h10000,
    parameter integer AW = 13,
    parameter logic [31:0] IBASE = 0
) (output logic finished);
    import control_pkg::*;
    localparam logic [32:0] BYTES = 33'd4 << AW;
    localparam logic [32:0] LIMIT = {1'b0,BASE} + BYTES;

    logic [31:0] address, code;
    state_t phase;
    integer checks = 0, crossings = 0, accepted = 0, seed = 32'h5710;
    wire imem_en, dmem_en;
    wire [31:0] imem_addr, dmem_addr, dmem_wdata;
    wire [3:0] dmem_wstrb;
    fault_t fault_info;
    debug_t debug_info;
    retire_t retire;

    // The clock stays low. Phases and operands are forced for each vector.
    rv32im_multicycle_core #(
        .RESET_PC(IBASE), .IMEM_BASE(IBASE), .IMEM_ADDR_WIDTH(1),
        .DMEM_BASE(BASE), .DMEM_ADDR_WIDTH(AW)
    ) dut (
        .clk(1'b0), .rst_n(1'b1), .imem_en(imem_en), .imem_addr(imem_addr),
        .imem_rdata(32'b0), .dmem_en(dmem_en), .dmem_addr(dmem_addr),
        .dmem_wdata(dmem_wdata), .dmem_wstrb(dmem_wstrb), .dmem_rdata(32'b0),
        .fault_info(fault_info), .debug_info(debug_info), .retire(retire)
    );

    task automatic check(input logic [31:0] addr, input logic [2:0] f3, input bit store);
        logic [32:0] size;
        logic in_range, misaligned;
        fault_cause_t cause;
        begin
            size = 33'd1 << f3[1:0];
            in_range = addr >= BASE && {1'b0,addr} + size <= LIMIT;
            misaligned = (addr & (size[31:0] - 1)) != 0;
            address = addr;
            // rs1=x1, rs2=x2, rd=x3, immediate zero
            code = store ? {7'b0,5'd2,5'd1,f3,5'b0,7'b0100011}
                         : {12'b0,5'd1,f3,5'd3,7'b0000011};
            force dut.dp.instr = code;
            force dut.dp.a = address;
            force dut.dp.b = 32'ha5c3_7e19;
            // Icarus evaluates a forced value once, so force again for each vector.
            // Saved and live addresses differ, exposing a wrong phase select.
            force dut.dp.aluout = ~address;
            phase = S_EX_MEM;
            force dut.controller.state = phase;
            #1;
            cause = NONE;
            if (misaligned) cause = store ? STORE_MISALIGNED : LOAD_MISALIGNED;
            else if (!in_range) cause = store ? STORE_ACCESS : LOAD_ACCESS;
            if (dut.alu_result !== addr || dut.fault_event !== cause ||
                dmem_en !== 0 || dmem_wstrb !== 0 || retire.retire_valid !== 0 ||
                dut.ctrl.aluout_write !== (cause == NONE) ||
                (!misaligned && dut.data_valid !== in_range))
                $fatal(1,"EX base=%h aw=%0d addr=%h f3=%b store=%b valid=%b fault=%0d expected=%0d",
                       BASE,AW,addr,f3,store,dut.data_valid,dut.fault_event,cause);
            checks++;
            if (cause == NONE) accepted++;
            if (misaligned && addr >= BASE && {1'b0,addr} < LIMIT && !in_range) crossings++;

            // Request phases receive aligned addresses only. Recheck the saved
            // address against an opposite live address.
            if (!misaligned) begin
                force dut.dp.a = ~address;
                force dut.dp.aluout = address;
                phase = store ? S_MEM_WR : S_MEM_RD_REQ;
                force dut.controller.state = phase;
                #1;
                if (dmem_en !== in_range || dmem_addr !== addr ||
                    (|dmem_wstrb) !== (store && in_range) ||
                    retire.retire_valid !== (store && in_range) ||
                    dut.fault_event !== (in_range ? NONE : (store ? STORE_ACCESS : LOAD_ACCESS)))
                    $fatal(1,"REQ base=%h aw=%0d addr=%h f3=%b store=%b en=%b fault=%0d",
                           BASE,AW,addr,f3,store,dmem_en,dut.fault_event);
                checks++;
            end
        end
    endtask

    task automatic all_widths(input logic [31:0] addr);
        begin
            check(addr,3'b000,0); check(addr,3'b001,0); check(addr,3'b010,0);
            check(addr,3'b100,0); check(addr,3'b101,0);
            check(addr,3'b000,1); check(addr,3'b001,1); check(addr,3'b010,1);
        end
    endtask

    initial begin
        finished = 0;
        for (integer i = -16; i <= 16; i++) begin
            all_widths(BASE + i);
            all_widths(LIMIT[31:0] + i);
            all_widths(i);
        end
        // Any single flipped address bit must be noticed at both ends.
        for (integer i = 0; i < 32; i++) begin
            all_widths(BASE ^ (32'b1 << i));
            all_widths((LIMIT[31:0] - 4) ^ (32'b1 << i));
        end
        for (integer i = 0; i < 2000; i++) begin
            all_widths($random(seed));
            all_widths(BASE + ($random(seed) & (BYTES[31:0] - 1)));
        end
        if (accepted == 0 || crossings == 0) $fatal(1,"Missing window coverage");
        $display("WINDOW base=%h aw=%0d checks=%0d accepted=%0d crossings=%0d",
                 BASE,AW,checks,accepted,crossings);
        finished = 1;
    end
endmodule

module rv32im_multicycle_core_window_tb;
    wire [4:0] finished;
    window_checker default_map (finished[0]);
    window_checker #(.BASE(32'hffff_fff0), .AW(2)) top_of_memory (finished[1]);
    window_checker #(.BASE(32'h0000_0000), .AW(13), .IBASE(32'h8000_0000)) zero_base (finished[2]);
    window_checker #(.BASE(32'h0000_0008), .AW(1)) smallest (finished[3]);
    window_checker #(.BASE(32'h8000_0000), .AW(29)) half_space (finished[4]);
    initial begin
        wait (&finished);
        $display("PASS: DMEM window matches the 33-bit reference in 5 configurations");
        $finish;
    end
endmodule
