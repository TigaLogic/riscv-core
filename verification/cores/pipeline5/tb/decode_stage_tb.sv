`timescale 1ns/1ps

module decode_stage_tb;
    import decode_pkg::*;
    parameter bit ENABLE_M = 1'b0;
    logic clk = 0;
    logic rst_n = 0, flush = 0, in_valid = 1, out_ready = 1, in_error = 0;
    logic [31:0] in_pc = 32'h1234, in_instr;
    logic wb_fire = 0, wb_reg_write = 1;
    logic [4:0] wb_rd;
    logic [31:0] wb_data;
    wire in_ready, out_valid;
    id_ex_t decoded;
    decode_stage #(.ENABLE_M(ENABLE_M)) dut (.*);

    task automatic tick;
        #2 clk = 1;
        #2 clk = 0;
    endtask

    task automatic operands(input logic [31:0] a, b);
        #1;
        if ({decoded.rs1_data, decoded.rs2_data} !== {a,b})
            $fatal(1, "instr=%h operands %h %h expected %h %h",
                   in_instr, decoded.rs1_data, decoded.rs2_data, a, b);
    endtask

    task automatic check_decode(input logic [31:0] word);
        logic [6:0] high;
        logic [2:0] f;
        logic legal, writes;
        logic [1:0] sources;
        begin
            in_instr = word;
            high = word[31:25];
            f = word[14:12];
            legal = 1;
            writes = 0;
            sources = 0;
            case (word[6:0])
                7'h33: begin
                    legal = high == 0 || (high == 32 && (f == 0 || f == 5)) ||
                            (ENABLE_M && high == 1);
                    sources = 2'b11;
                    writes = 1;
                end
                7'h13: begin
                    legal = (f != 1 && f != 5) || high == 0 || (f == 5 && high == 32);
                    sources = 2'b10;
                    writes = 1;
                end
                7'h03: begin
                    legal = f < 3 || f == 4 || f == 5;
                    sources = 2'b10;
                    writes = 1;
                end
                7'h23: begin
                    legal = f < 3;
                    sources = 2'b11;
                end
                7'h63: begin
                    legal = f != 2 && f != 3;
                    sources = 2'b11;
                end
                7'h67: begin
                    legal = f == 0;
                    sources = 2'b10;
                    writes = 1;
                end
                7'h17, 7'h37, 7'h6f: writes = 1;
                7'h0f: legal = f == 0;
                7'h73: legal = word == 32'h73 || word == 32'h00100073;
                default: legal = 0;
            endcase
            #1;
            if ({decoded.pc,decoded.instr,decoded.rs1,decoded.rs2,decoded.rd,decoded.funct3}
                !== {in_pc,word,word[19:15],word[24:20],word[11:7],f})
                $fatal(1, "field mismatch %h",word);
            if ({decoded.uses_rs1,decoded.uses_rs2} !== (legal ? sources : 2'b00) ||
                decoded.illegal_instr !== !legal ||
                decoded.mdu_en !== (ENABLE_M && word[6:0] == 7'h33 && high == 1) ||
                decoded.reg_write !== (legal && writes && word[11:7] != 0) ||
                decoded.mem_read !== (legal && word[6:0] == 7'h03) ||
                decoded.mem_write !== (legal && word[6:0] == 7'h23) ||
                decoded.branch_en !== (legal && word[6:0] == 7'h63) ||
                decoded.ecall_req !== (word == 32'h73) ||
                decoded.ebreak_req !== (word == 32'h00100073))
                $fatal(1, "control mismatch %h",word);
        end
    endtask

    task automatic quiet;
        #1;
        if ({decoded.uses_rs1,decoded.uses_rs2,decoded.reg_write,decoded.mem_read,
             decoded.mem_write,decoded.branch_en,decoded.next_pc_sel,decoded.illegal_instr,decoded.mdu_en,
             decoded.ecall_req,decoded.ebreak_req} !== 0)
            $fatal(1, "unsafe control %h",in_instr);
        operands(0,0);
    endtask

    integer i;
    initial begin
        in_instr = 32'h002081b3; // add x3,x1,x2
        wb_rd = 1;
        wb_data = 99;
        wb_fire = 1;
        tick();
        if ({out_valid,in_ready} !== 0) $fatal(1, "reset");
        rst_n = 1;
        for (i = 1; i < 32; i++) begin
            wb_rd = i;
            wb_data = i;
            tick();
        end
        wb_fire = 0;
        for (i = 0; i < 131072; i++)
            check_decode({i[16:10],5'd2,5'd1,i[9:7],5'd3,i[6:0]});
        check_decode(32'h00000073);
        check_decode(32'h00100073);
        check_decode(32'h00002003); // lw x0,0(x0)
        if (!decoded.uses_rs1 || !decoded.mem_read || decoded.reg_write)
            $fatal(1, "load to x0 lost its access");
        check_decode(32'h002081b3);
        operands(1,2);
        // Sample before the write edge so RF updates cannot mask missing bypass.
        wb_fire = 1;
        wb_data = 32'hface_b00c;
        wb_rd = 1;
        operands(wb_data,2);
        wb_rd = 2;
        operands(1,wb_data);
        in_instr = 32'h00212023; // sw x2,0(x2)
        operands(wb_data,wb_data);
        in_instr = 32'h00208063; // beq x1,x2,0
        operands(1,wb_data);
        in_instr = 32'h00208193; // addi x3,x1,2
        operands(1,0);
        if (decoded.imm !== 2) $fatal(1, "I immediate");
        in_instr = 32'h000001b3;
        wb_rd = 0;
        operands(0,0);
        tick();
        operands(0,0);
        in_instr = 32'h002081b3;
        wb_rd = 1;
        wb_reg_write = 0;
        operands(1,2);
        tick();
        wb_reg_write = 1;
        wb_fire = 0;
        operands(1,2);
        tick();
        out_ready = 0;
        #1;
        if ({out_valid,in_ready} !== 2'b10) $fatal(1, "stall");
        wb_fire = 1;
        operands(wb_data,2);
        tick();
        wb_fire = 0;
        operands(32'hface_b00c,2);
        flush = 1;
        wb_rd = 2;
        wb_data = 42;
        wb_fire = 1;
        quiet();
        if ({in_ready,out_valid} !== 0) $fatal(1, "flush");
        tick();
        flush = 0;
        wb_fire = 0;
        out_ready = 1;
        operands(32'hface_b00c,42);
        in_error = 1;
        in_instr = 32'hffffffff;
        quiet();
        if ({out_valid,in_ready,decoded.fetch_error} !== 3'b111) $fatal(1, "fetch error");
        in_instr = 32'h00212023;
        quiet();
        in_error = 0;
        in_valid = 0;
        quiet();
        if ({out_valid,in_ready,decoded.fetch_error} !== 3'b010) $fatal(1, "bubble");
        rst_n = 0;
        wb_fire = 1;
        wb_data = 999;
        tick();
        rst_n = 1;
        wb_fire = 0;
        in_valid = 1;
        in_instr = 32'h002081b3;
        operands(32'hface_b00c,42);
        $display("PASS: decode_stage 131072 encodings, RF and WB bypass, ENABLE_M=%0d",ENABLE_M);
        $finish;
    end
endmodule
