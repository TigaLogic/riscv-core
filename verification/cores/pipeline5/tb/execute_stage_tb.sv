`timescale 1ns/1ps

module execute_stage_tb;
    import decode_pkg::*;
    import execute_pkg::*;
    logic clk = 0, rst_n = 1, flush = 0, out_ready = 1;
    logic valid = 1, fetch_error = 0, wb_fire = 0;
    logic [31:0] pc = 32'h1000, instr = 0, wb_data;
    logic [4:0] wb_rd;
    wire in_valid, in_ready, out_valid, redirect_valid;
    wire [31:0] redirect_pc;
    id_ex_t decoded;
    ex_mem_t executed;
    integer checks = 0;

    decode_stage id (
        .clk(clk), .rst_n(rst_n), .flush(1'b0), .in_valid(valid), .in_ready(),
        .in_pc(pc), .in_instr(instr), .in_error(fetch_error),
        .out_valid(in_valid), .out_ready(in_ready), .decoded(decoded),
        .wb_fire(wb_fire), .wb_reg_write(1'b1), .wb_rd(wb_rd), .wb_data(wb_data)
    );
    execute_stage dut (.*);

    task automatic seed_rf(input logic [31:0] a, b);
        wb_fire = 1;
        wb_rd = 1;
        wb_data = a;
        #1 clk = 1;
        #1 clk = 0;
        wb_rd = 2;
        wb_data = b;
        #1 clk = 1;
        #1 clk = 0;
        wb_fire = 0;
    endtask

    wire [2:0] faults = {executed.target_misaligned,executed.load_misaligned,
                         executed.store_misaligned};
    task automatic check_flow(input logic [31:0] expected_pc, input logic redirect,
                              input logic [2:0] expected_faults);
        #1;
        checks++;
        if ({out_valid,in_ready,executed.pc,executed.instr,executed.next_pc,
             redirect_valid,faults} !== {1'b1,out_ready,pc,instr,expected_pc,redirect,expected_faults}
            || (redirect && redirect_pc !== expected_pc))
            $fatal(1,"flow instr=%h pc=%h next=%h expected=%h redirect=%b faults=%b",
                   instr,pc,executed.next_pc,expected_pc,redirect_valid,faults);
        if (expected_faults != 0 && {executed.reg_write,executed.mem_read,executed.mem_write} !== 0)
            $fatal(1,"fault side effect %h",instr);
    endtask

    task automatic result(input logic [31:0] word, expected);
        instr = word;
        check_flow(pc+4,0,0);
        if ({executed.reg_write,executed.rd,executed.result} !== {1'b1,word[11:7],expected})
            $fatal(1,"result instr=%h got=%h expected=%h",word,executed.result,expected);
    endtask

    task automatic quiet;
        #1;
        if ({redirect_valid,executed.reg_write,executed.mem_read,executed.mem_write,faults} !== 0)
            $fatal(1,"unexpected side effect %h",instr);
    endtask

    integer f, lane, store, relation;
    logic [31:0] a, b;
    logic taken, bad;
    ex_mem_t held;
    initial begin
        seed_rf(32'h80000001,33);
        result(32'h002081b3,32'h80000022); // ADD
        result(32'h402081b3,32'h7fffffe0); // SUB
        result(32'h002091b3,2);           // SLL
        result(32'h0020a1b3,1);           // SLT
        result(32'h0020b1b3,0);           // SLTU
        result(32'h0020c1b3,32'h80000020);
        result(32'h0020d1b3,32'h40000000);
        result(32'h4020d1b3,32'hc0000000);
        result(32'h0020e1b3,32'h80000021);
        result(32'h0020f1b3,1);
        result(32'hfff08193,32'h80000000); // ADDI -1
        result(32'hdeadb1b7,32'hdeadb000); // LUI
        result(32'hfffff197,0);           // AUIPC -4096

        // Compare signed and unsigned extrema in both orders, plus equality.
        for (relation = 0; relation < 3; relation++) begin
            a = relation == 0 ? 32'h80000000 : 32'h7fffffff;
            b = relation == 1 ? 32'h80000000 : 32'h7fffffff;
            seed_rf(a,b);
            for (f = 0; f < 8; f++) if (f != 2 && f != 3) begin
                case (f)
                    0: taken = relation == 2;
                    1: taken = relation != 2;
                    4: taken = relation == 0;
                    5: taken = relation != 0;
                    6: taken = relation == 1;
                    7: taken = relation != 1;
                    default: taken = 0;
                endcase
                instr = {7'h7f,5'd2,5'd1,f[2:0],5'h19,7'h63}; // -8
                check_flow(taken ? pc-8 : pc+4,taken,0);
                instr = {7'b0,5'd2,5'd1,f[2:0],5'd2,7'h63}; // +2
                check_flow(taken ? pc+2 : pc+4,0,taken ? 3'b100 : 3'b000);
            end
        end

        pc = 32'hffff_fffc;
        instr = 32'h008001ef; // jal x3,+8
        out_ready = 0;
        check_flow(4,0,0);
        held = executed;
        #5;
        if (executed !== held || redirect_valid) $fatal(1,"stalled jump");
        out_ready = 1;
        check_flow(4,1,0);
        if ({executed.reg_write,executed.result} !== {1'b1,32'b0}) $fatal(1,"link wrap");
        instr = 32'h002001ef;
        check_flow(32'hffff_fffe,0,4);
        pc = 32'h1000;
        instr = 32'hffd081e7; // jalr x3,-3(x1)
        for (lane = 0; lane < 4; lane++) begin
            seed_rf(32'h2003+lane,32'hdeadbeef);
            check_flow(32'h2000+(lane & 2),lane < 2,lane < 2 ? 0 : 4);
            if (lane < 2 && {executed.reg_write,executed.result} !== {1'b1,32'h1004})
                $fatal(1,"JALR link");
        end
        seed_rf(32'hffff_ffff,0);
        instr = 32'h001081e7; // jalr x3,1(x1) wraps to zero
        check_flow(0,1,0);
        instr = 32'h0040006f; // jal x0,+4 still redirects
        check_flow(pc+4,1,0);
        if (executed.reg_write) $fatal(1,"x0 link");

        seed_rf(32'h10004,32'hfeedbeef);
        for (store = 0; store < 2; store++)
            for (f = 0; f < 8; f++)
                if (f <= 2 || (!store && (f == 4 || f == 5)))
                    for (lane = 0; lane < 4; lane++) begin
                        if (store)
                            instr = {7'h7f,5'd2,5'd1,f[2:0],5'd28+lane[4:0],7'h23};
                        else
                            instr = {12'hffc+lane[11:0],5'd1,f[2:0],5'd3,7'h03};
                        bad = (f == 2 && lane != 0) || ((f == 1 || f == 5) && lane[0]);
                        check_flow(pc+4,0,bad ? (store ? 1 : 2) : 0);
                        if (executed.mem_addr !== 32'h10000+lane || executed.funct3 !== f[2:0] ||
                            executed.mem_write !== (store && !bad) ||
                            executed.mem_read !== (!store && !bad) ||
                            executed.reg_write !== (!store && !bad) ||
                            (store && executed.store_data !== 32'hfeedbeef))
                            $fatal(1,"memory instr=%h lane=%d",instr,lane);
                    end

        instr = 32'hffc0a003; // lw x0,-4(x1)
        check_flow(pc+4,0,0);
        if ({executed.mem_read,executed.reg_write} !== 2'b10) $fatal(1,"load to x0");
        instr = 32'h0020a023;
        flush = 1;
        quiet();
        if ({out_valid,in_ready} !== 0) $fatal(1,"flush");
        flush = 0;
        instr = 32'h008001ef;
        valid = 0;
        quiet();
        if (out_valid !== 0) $fatal(1,"bubble");
        valid = 1;
        rst_n = 0;
        quiet();
        if ({out_valid,in_ready} !== 0) $fatal(1,"reset");
        rst_n = 1;
        fetch_error = 1;
        quiet();
        if ({out_valid,executed.fetch_error} !== 2'b11) $fatal(1,"fetch fault");
        fetch_error = 0;
        instr = 32'hffffffff;
        quiet();
        if (!executed.illegal_instr) $fatal(1,"illegal");
        instr = 32'h00000073;
        quiet();
        if (!executed.ecall_req) $fatal(1,"ecall");
        instr = 32'h00100073;
        quiet();
        if (!executed.ebreak_req) $fatal(1,"ebreak");
        if (checks != 91) $fatal(1,"check count %d",checks);
        $display("PASS: execute_stage ALU, control flow and alignment (%0d vectors)",checks);
        $finish;
    end
endmodule
