`timescale 1ns/1ps

module hazard_detection_tb;
    import decode_pkg::*;
    logic id_valid, uses_rs1, uses_rs2;
    logic [4:0] rs1, rs2, ex_rd, mem_rd;
    logic ex_valid, ex_reg_write, ex_load, mem_valid, mem_reg_write, mem_load, load_to_wb;
    wire id_load_wait;
    hazard_detection dut (.*);

    // Exercise the actual decode flags, including instructions with overlapping
    // immediate fields, illegal words, fetch faults and flushed tokens.
    logic [31:0] instr;
    logic valid = 1, error = 0, flush = 0;
    wire decoded_valid;
    id_ex_t decoded;
    decode_stage id (
        .clk(1'b0), .rst_n(1'b1), .flush(flush), .in_valid(valid), .in_ready(),
        .in_pc(32'b0), .in_instr(instr), .in_error(error),
        .out_valid(decoded_valid), .out_ready(1'b1), .decoded(decoded),
        .wb_fire(1'b0), .wb_reg_write(1'b0), .wb_rd(5'b0), .wb_data(32'b0)
    );

    integer checks = 0, words = 0;
    function automatic logic [4:0] index(input logic [1:0] tag);
        case (tag)
            0: index = 0;
            1: index = 1;
            2: index = 2;
            default: index = 31;
        endcase
    endfunction

    // Look up the youngest writer separately for each source.
    function automatic logic waits_for(input logic used, input logic [4:0] src);
        if (!id_valid || !used || src == 0)
            waits_for = 0;
        else if (ex_valid && ex_reg_write && ex_rd == src)
            waits_for = ex_load;
        else if (mem_valid && mem_reg_write && mem_rd == src)
            waits_for = mem_load && !load_to_wb;
        else
            waits_for = 0;
    endfunction

    task automatic instruction(input logic [31:0] word, input logic [1:0] uses,
                               input logic expected);
        instr = word;
        #1;
        id_valid = decoded_valid;
        uses_rs1 = decoded.uses_rs1;
        uses_rs2 = decoded.uses_rs2;
        rs1 = decoded.rs1;
        rs2 = decoded.rs2;
        #1;
        if ({uses_rs1,uses_rs2,id_load_wait} !== {uses,expected})
            $fatal(1,"instr=%h sources=%b%b stall=%b expected=%b%b",word,uses_rs1,uses_rs2,
                   id_load_wait,uses,expected);
        words++;
    endtask

    integer n;
    initial begin
        instr = 0;
        for (n = 0; n < 262144; n++) begin
            {id_valid,uses_rs1,uses_rs2,ex_valid,ex_reg_write,ex_load,mem_valid,
             mem_reg_write,mem_load,load_to_wb} = n[17:8];
            rs1 = index(n[7:6]);
            rs2 = index(n[5:4]);
            ex_rd = index(n[3:2]);
            mem_rd = index(n[1:0]);
            #1;
            if (id_load_wait !== (waits_for(uses_rs1,rs1) || waits_for(uses_rs2,rs2)))
                $fatal(1,"producer priority vector %h",n);
            checks++;
        end
        ex_valid = 1;
        ex_reg_write = 1;
        ex_load = 1;
        ex_rd = 2;
        mem_valid = 0;
        instruction(32'h002081b3,2'b11,1); // add x3,x1,x2
        instruction(32'h00010193,2'b10,1); // addi x3,x2,0
        instruction(32'h00208193,2'b10,0); // addi x3,x1,2
        instruction(32'h00209193,2'b10,0); // slli x3,x1,2
        instruction(32'h00208183,2'b10,0); // lb x3,2(x1)
        instruction(32'h00012183,2'b10,1); // lw x3,0(x2)
        instruction(32'h0020a023,2'b11,1); // sw x2,0(x1)
        instruction(32'h00112023,2'b11,1); // sw x1,0(x2)
        instruction(32'h00208463,2'b11,1); // beq x1,x2,+8
        instruction(32'h00110463,2'b11,1); // beq x2,x1,+8
        instruction(32'h000101e7,2'b10,1); // jalr x3,0(x2)
        instruction(32'h002081e7,2'b10,0); // jalr x3,2(x1)
        instruction(32'h002101b7,2'b00,0); // lui, both bit fields match
        instruction(32'h00210197,2'b00,0); // auipc
        instruction(32'h002101ef,2'b00,0); // jal
        instruction(32'h0021000f,2'b00,0); // fence
        instruction(32'h022101b3,2'b00,0); // M disabled
        instruction(32'h00212183,2'b10,1); // lw x3,2(x2)
        error = 1;
        instruction(32'h002101b3,2'b00,0);
        error = 0;
        flush = 1;
        instruction(32'h002101b3,2'b00,0);
        flush = 0;
        valid = 0;
        instruction(32'h002101b3,2'b00,0);
        valid = 1;
        ex_rd = 0;
        instruction(32'h000001b3,2'b11,0); // add x3,x0,x0
        $display("PASS: hazard_detection load-use %0d vectors, %0d decode cases",checks,words);
        $finish;
    end
endmodule
