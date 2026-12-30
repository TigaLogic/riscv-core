`timescale 1ns/1ps

module forwarding_unit_tb;
    import decode_pkg::*;
    import execute_pkg::*;
    import memory_pkg::*;
    logic clk = 0, rst_n = 0, flush = 0, idex_valid = 1, ex_fire = 0;
    logic mem_valid, wb_valid;
    id_ex_t resident, operands, expected;
    ex_mem_t operation;
    mem_wb_t commit;
    wire load_wait;
    integer vectors = 0;
    forwarding_unit dut (
        .mem_valid(mem_valid), .mem_reg_write(operation.reg_write), .mem_read(operation.mem_read),
        .mem_rd(operation.rd), .mem_result(operation.result),
        .wb_valid(wb_valid), .wb_reg_write(commit.reg_write),
        .wb_rd(commit.rd), .wb_result(commit.result),
        .*
    );

    task automatic tick;
        #2 clk = 1;
        #2 clk = 0;
    endtask

    task automatic check_pair(input logic [31:0] a,b, input logic waiting);
        expected = resident;
        expected.rs1_data = a;
        expected.rs2_data = b;
        #1;
        if (operands !== expected || load_wait !== waiting)
            $fatal(1,"case %0d got %h %h wait %b expected %h %h wait %b",
                   vectors,operands.rs1_data,operands.rs2_data,load_wait,a,b,waiting);
        vectors++;
    endtask

    // Resolve the older producer first, then override with the younger one.
    task automatic reference_read(input logic used, input logic [4:0] rs,
                                  input logic [31:0] original,
                                  output logic [31:0] value, output logic waiting);
        value = original;
        waiting = 0;
        if (used && rs != 0 && idex_valid) begin
            if (wb_valid && commit.reg_write && commit.rd == rs)
                value = commit.result;
            if (mem_valid && operation.reg_write && operation.rd == rs) begin
                waiting = operation.mem_read;
                value = waiting ? original : operation.result;
            end
        end
    endtask

    integer n;
    logic [31:0] a,b;
    logic wait_a,wait_b;
    initial begin
        resident = '0;
        resident.pc = 32'h1200;
        resident.instr = 32'h006283b3;
        resident.rs1 = 5;
        resident.rs2 = 6;
        resident.uses_rs1 = 1;
        resident.uses_rs2 = 1;
        resident.rs1_data = 11;
        resident.rs2_data = 22;
        operation = '0;
        commit = '0;
        operation.result = 32'hface1234;
        commit.result = 32'hbadc0ffe;
        mem_valid = 0;
        wb_valid = 0;
        tick();
        rst_n = 1;

        // Sweep both stage qualifiers, colliding sources, x0 and stale payloads.
        for (n=0; n<8192; n++) begin
            {idex_valid,resident.uses_rs1,resident.uses_rs2,mem_valid,operation.reg_write,
             operation.mem_read,wb_valid,commit.reg_write} = n[12:5];
            resident.rs1 = n[0] ? 5 : 0;
            resident.rs2 = n[1] ? 5 : 6;
            resident.rs1_data = n[0] ? 11 : 0;
            operation.rd = n[3:2];
            if (n[3:2] == 1) operation.rd = 5;
            if (n[3:2] == 2) operation.rd = 6;
            commit.rd = n[4] ? 5 : 6;
            reference_read(resident.uses_rs1,resident.rs1,resident.rs1_data,a,wait_a);
            reference_read(resident.uses_rs2,resident.rs2,resident.rs2_data,b,wait_b);
            check_pair(a,b,wait_a || wait_b);
        end
        idex_valid = 1;
        resident.uses_rs1 = 1;
        resident.uses_rs2 = 1;
        resident.rs1 = 5;
        resident.rs2 = 6;
        resident.rs1_data = 11;
        mem_valid = 1;
        wb_valid = 1;
        operation.rd = 5;
        commit.rd = 5;
        operation.reg_write = 1;
        commit.reg_write = 1;
        operation.mem_read = 1;
        check_pair(11,22,1);
        tick();
        // The older WB has left; a load is still outstanding.
        wb_valid = 0;
        repeat (6) begin
            check_pair(11,22,1);
            tick();
        end
        mem_valid = 0;
        wb_valid = 1;
        commit.result = 32'hffff_ff80;
        check_pair(32'hffff_ff80,22,0);
        tick();
        wb_valid = 0;
        repeat (8) begin
            check_pair(32'hffff_ff80,22,0);
            tick();
        end
        ex_fire = 1;
        tick();
        ex_fire = 0;
        check_pair(11,22,0);

        // WB resolves rs2 while rs1 waits for a younger load.
        mem_valid = 1;
        wb_valid = 1;
        commit.rd = 6;
        commit.result = 66;
        check_pair(11,66,1);
        tick();
        wb_valid = 0;
        repeat (3) begin
            check_pair(11,66,1);
            tick();
        end
        mem_valid = 0;
        wb_valid = 1;
        commit.rd = 5;
        commit.result = 55;
        check_pair(55,66,0);
        tick();
        wb_valid = 0;
        check_pair(55,66,0);
        flush = 1;
        tick();
        flush = 0;
        check_pair(11,22,0);

        mem_valid = 1;
        operation.mem_read = 0;
        operation.result = 77;
        wb_valid = 1;
        commit.rd = 6;
        check_pair(77,55,0);
        tick();
        mem_valid = 0;
        wb_valid = 0;
        check_pair(77,55,0);
        rst_n = 0;
        tick();
        rst_n = 1;
        check_pair(11,22,0);
        commit.rd = 0;
        resident.rs1 = 0;
        resident.rs1_data = 0;
        wb_valid = 1;
        check_pair(0,22,0);
        $display("PASS: forwarding_unit priority and hold %0d checks",vectors);
        $finish;
    end
endmodule
