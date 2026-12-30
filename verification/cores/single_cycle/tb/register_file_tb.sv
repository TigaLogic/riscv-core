`timescale 1ns/1ps

module register_file_tb;
    logic clk = 1'b0;
    logic reg_write = 1'b0;
    logic [4:0] rs1 = 5'd0;
    logic [4:0] rs2 = 5'd0;
    logic [4:0] rd = 5'd0;
    logic [31:0] wb_data = 32'h0000_0000;
    logic [31:0] rs1_data, rs2_data;

    logic [31:0] expected_regs [0:31];
    integer checks = 0;

    always #5 clk = ~clk;

    register_file dut (
        .clk(clk), .reg_write(reg_write),
        .rs1(rs1), .rs2(rs2), .rd(rd), .wb_data(wb_data),
        .rs1_data(rs1_data), .rs2_data(rs2_data)
    );

    task automatic check_reads(input string description);
        if (rs1_data !== expected_regs[rs1] || rs2_data !== expected_regs[rs2])
            $fatal(1, "%s: rs1=x%0d expected=%h got=%h rs2=x%0d expected=%h got=%h",
                   description, rs1, expected_regs[rs1], rs1_data,
                   rs2, expected_regs[rs2], rs2_data);

        checks = checks + 1;
        $display("PASS %04d: %s (rs1=%02d data1=%h rs2=%02d data2=%h)",
                 checks, description, rs1, rs1_data, rs2, rs2_data);
    endtask

    // Compare the old values before the rising edge and the expected values
    // after the nonblocking write. All addressed registers are initialized
    // by the test before this task is used for ordinary register reads.
    task automatic exercise_write(
        input logic        enable,
        input logic [4:0]  write_index,
        input logic [31:0] write_data,
        input logic [4:0]  read_index_a,
        input logic [4:0]  read_index_b,
        input string       description
    );
        @(negedge clk);
        #1;
        reg_write = enable;
        rd = write_index;
        wb_data = write_data;
        rs1 = read_index_a;
        rs2 = read_index_b;
        #1;
        check_reads({description, " before rising edge"});

        @(posedge clk);
        #1;
        if (enable && write_index != 5'd0)
            expected_regs[write_index] = write_data;
        check_reads({description, " after rising edge"});
    endtask

    initial begin
        #10000;
        $fatal(1, "Register file testbench timed out");
    end

    initial begin
        if ($test$plusargs("dump")) begin
            $dumpfile("register_file_tb.vcd");
            $dumpvars(0, register_file_tb);
        end

        // Only x0 has a defined value before the first writes.
        expected_regs[0] = 32'h0000_0000;
        #1;
        check_reads("x0 before any writes");
        exercise_write(1, 0, 32'hFFFF_FFFF, 0, 0, "attempt to write x0");

        // Initialize all ordinary registers through the real write port.
        // Each new word is distinct and both read addresses are known after
        // the write edge.
        for (integer index = 1; index < 32; index = index + 1) begin
            @(negedge clk);
            #1;
            reg_write = 1'b1;
            rd = index[4:0];
            wb_data = 32'hA5A5_0000 ^ (index * 32'h0101_0101);
            rs1 = index[4:0];
            rs2 = rd - 5'd1;
            @(posedge clk);
            #1;
            expected_regs[index] = wb_data;
            check_reads($sformatf("initialize x%0d", index));
        end

        @(negedge clk);
        #1;
        reg_write = 1'b0;
        // Exhaustively exercise the two independent read addresses.
        // Writes are disabled throughout, regardless of the clock phase.
        for (integer first = 0; first < 32; first = first + 1) begin
            for (integer second = 0; second < 32; second = second + 1) begin
                #1;
                rs1 = first[4:0];
                rs2 = second[4:0];
                #1;
                check_reads($sformatf("independent read pair x%0d/x%0d", first, second));
            end
        end

        exercise_write(1, 0, 32'hDEAD_C0DE, 0, 31, "x0 write blocked");
        exercise_write(0, 15, 32'h0000_0000, 15, 0, "disabled write");
        exercise_write(1, 7, 32'h89AB_CDEF, 7, 7, "both ports read write destination");
        exercise_write(1, 7, 32'h0000_0000, 3, 7, "consecutive overwrite");
        exercise_write(1, 31, 32'hFFFF_FFFF, 31, 1, "write highest register");
        exercise_write(1, 1, 32'h8000_0001, 0, 1, "write lowest ordinary register");
        exercise_write(1, 20, 32'h1357_9BDF, 3, 17, "write independent of both read addresses");
        exercise_write(0, 31, 32'h1234_5678, 31, 31, "disabled write to highest register");

        // Change write inputs during the high phase. No register may change
        // until the next rising edge, even if the address is read.
        #1;
        reg_write = 1'b1;
        rd = 5'd9;
        wb_data = 32'hFEDC_BA98;
        rs1 = 5'd9;
        rs2 = 5'd10;
        #1;
        check_reads("enable write while clock high");
        @(negedge clk);
        #1;
        check_reads("enabled write at falling edge");
        @(posedge clk);
        #1;
        expected_regs[9] = 32'hFEDC_BA98;
        check_reads("enabled write at rising edge");

        #1;
        rd = 5'd10;
        wb_data = 32'h0000_0000;
        #1;
        check_reads("change write address and data while clock high");
        @(negedge clk);
        #1;
        check_reads("new address at falling edge");
        @(posedge clk);
        #1;
        expected_regs[10] = 32'h0000_0000;
        check_reads("new address at rising edge");

        #1;
        reg_write = 1'b0;
        rs1 = 5'd1;
        rs2 = 5'd31;
        #1;
        check_reads("combinational reads while clock high");
        @(negedge clk);
        #1;
        rs1 = 5'd7;
        rs2 = 5'd0;
        #1;
        check_reads("combinational reads while clock low");

        // Revisit every register after the directed overwrite and hold tests.
        for (integer index = 0; index < 32; index = index + 1) begin
            #1;
            rs1 = index[4:0];
            rs2 = 5'd31 - rs1;
            #1;
            check_reads($sformatf("final readback x%0d/x%0d", rs1, rs2));
        end

        if (checks != 1114)
            $fatal(1, "Expected 1114 checks, executed %0d", checks);
        $display("PASS: all %0d register file checks passed.", checks);
        $finish;
    end
endmodule
