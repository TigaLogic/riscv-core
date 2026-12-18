`timescale 1ns/1ps

module instruction_fetch_tb;
    localparam integer DEFAULT_MEM = 0;
    localparam integer RELOCATED_MEM = 1;
    localparam integer TOP_MEM = 2;
    localparam integer MISALIGNED_MEM = 3;
    localparam integer EXTERNAL_MEM = 4;

    logic clk = 1'b0;
    logic [4:0] rst = '1;
    logic [4:0] fetch_en = '0;
    wire [31:0] pc [0:4];
    wire [31:0] instr [0:4];
    wire [4:0] fetch_valid, access_fault, halted;

    logic external_fault = 1'b0;
    localparam logic [31:0] EXTERNAL_INSTR = 32'hA5A5_5A5A;
    integer checks = 0;

    always #5 clk = ~clk;

    instruction_fetch_top #(
        .INIT_FILE("verification/data/imem_test.hex")
    ) dut (
        .clk(clk), .rst(rst[DEFAULT_MEM]), .fetch_en(fetch_en[DEFAULT_MEM]),
        .pc(pc[DEFAULT_MEM]), .instr(instr[DEFAULT_MEM]),
        .fetch_valid(fetch_valid[DEFAULT_MEM]),
        .imem_access_fault(access_fault[DEFAULT_MEM]), .halted(halted[DEFAULT_MEM])
    );

    instruction_fetch_top #(
        .DEPTH_WORDS(3),
        .BASE_ADDR(32'h0000_1000),
        .RESET_VECTOR(32'h0000_1000),
        .INIT_FILE("verification/data/imem_small_test.hex")
    ) dut_relocated (
        .clk(clk), .rst(rst[RELOCATED_MEM]), .fetch_en(fetch_en[RELOCATED_MEM]),
        .pc(pc[RELOCATED_MEM]), .instr(instr[RELOCATED_MEM]),
        .fetch_valid(fetch_valid[RELOCATED_MEM]),
        .imem_access_fault(access_fault[RELOCATED_MEM]), .halted(halted[RELOCATED_MEM])
    );

    // This IMEM ends at the address-space boundary. Reset starts at word 1.
    instruction_fetch_top #(
        .DEPTH_WORDS(3),
        .BASE_ADDR(32'hFFFF_FFF4),
        .RESET_VECTOR(32'hFFFF_FFF8),
        .INIT_FILE("verification/data/imem_small_test.hex")
    ) dut_top (
        .clk(clk), .rst(rst[TOP_MEM]), .fetch_en(fetch_en[TOP_MEM]),
        .pc(pc[TOP_MEM]), .instr(instr[TOP_MEM]),
        .fetch_valid(fetch_valid[TOP_MEM]),
        .imem_access_fault(access_fault[TOP_MEM]), .halted(halted[TOP_MEM])
    );

    instruction_fetch_top #(
        .DEPTH_WORDS(3),
        .BASE_ADDR(32'h0000_1000),
        .RESET_VECTOR(32'h0000_1002),
        .INIT_FILE("verification/data/imem_small_test.hex")
    ) dut_misaligned (
        .clk(clk), .rst(rst[MISALIGNED_MEM]), .fetch_en(fetch_en[MISALIGNED_MEM]),
        .pc(pc[MISALIGNED_MEM]), .instr(instr[MISALIGNED_MEM]),
        .fetch_valid(fetch_valid[MISALIGNED_MEM]),
        .imem_access_fault(access_fault[MISALIGNED_MEM]), .halted(halted[MISALIGNED_MEM])
    );

    // Exercise the external core interface with a fault that can deassert
    // after being sampled, unlike the immutable ROM's address fault.
    assign access_fault[EXTERNAL_MEM] = external_fault;
    instruction_fetch dut_external (
        .clk(clk), .rst(rst[EXTERNAL_MEM]), .fetch_en(fetch_en[EXTERNAL_MEM]),
        .imem_addr(pc[EXTERNAL_MEM]), .imem_rdata(EXTERNAL_INSTR),
        .imem_access_fault(external_fault), .instr(instr[EXTERNAL_MEM]),
        .fetch_valid(fetch_valid[EXTERNAL_MEM]), .halted(halted[EXTERNAL_MEM])
    );

    // Independent expected values for the supplied default image.
    function automatic logic [31:0] default_word(input integer index);
        case (index)
            0:       default_word = 32'h0050_0093;
            1:       default_word = 32'h0030_0113;
            2:       default_word = 32'h0020_81B3;
            3:       default_word = 32'h0220_8233;
            4:       default_word = 32'h0010_0073;
            255:     default_word = 32'h0000_0013;
            default: default_word = 32'h0000_0000;
        endcase
    endfunction

    task automatic check_fetch(
        input integer      instance_id,
        input logic [31:0] expected_pc,
        input logic [31:0] expected_instr,
        input logic        expected_valid,
        input logic        expected_fault,
        input logic        expected_halted,
        input string       description
    );
        if (pc[instance_id] !== expected_pc ||
            instr[instance_id] !== expected_instr ||
            fetch_valid[instance_id] !== expected_valid ||
            access_fault[instance_id] !== expected_fault ||
            halted[instance_id] !== expected_halted)
            $fatal(1, "%s instance=%0d expected pc=%h instr=%h valid/fault/halted=%b%b%b got %h %h %b%b%b",
                   description, instance_id, expected_pc, expected_instr,
                   expected_valid, expected_fault, expected_halted,
                   pc[instance_id], instr[instance_id], fetch_valid[instance_id],
                   access_fault[instance_id], halted[instance_id]);
        checks = checks + 1;
        $display("PASS %03d: %s (instance=%0d pc=%h instr=%h valid=%b fault=%b halted=%b)",
                 checks, description, instance_id, pc[instance_id],
                 instr[instance_id], fetch_valid[instance_id],
                 access_fault[instance_id], halted[instance_id]);
    endtask

    task automatic check_edge(
        input integer      instance_id,
        input logic [31:0] expected_pc,
        input logic [31:0] expected_instr,
        input logic        expected_valid,
        input logic        expected_fault,
        input logic        expected_halted,
        input string       description
    );
        @(posedge clk);
        #1;
        check_fetch(instance_id, expected_pc, expected_instr, expected_valid,
                    expected_fault, expected_halted, description);
    endtask

    task automatic drive_inputs(
        input integer instance_id,
        input logic   reset_value,
        input logic   enable_value
    );
        @(negedge clk);
        #1;
        rst[instance_id] = reset_value;
        fetch_en[instance_id] = enable_value;
        #1;
    endtask

    initial begin
        #10000;
        $fatal(1, "Instruction fetch testbench timed out");
    end

    initial begin
        if ($test$plusargs("dump")) begin
            $dumpfile("instruction_fetch_tb.vcd");
            $dumpvars(0, instruction_fetch_tb);
        end

        @(posedge clk);
        #1;
        check_fetch(DEFAULT_MEM, 0, default_word(0), 0, 0, 0, "default reset");
        check_fetch(RELOCATED_MEM, 32'h0000_1000, 32'h1111_1111, 0, 0, 0, "relocated reset");
        check_fetch(TOP_MEM, 32'hFFFF_FFF8, 32'h2222_2222, 0, 0, 0, "high reset vector");
        check_fetch(MISALIGNED_MEM, 32'h0000_1002, 0, 0, 1, 0, "misaligned reset address");
        check_fetch(EXTERNAL_MEM, 0, EXTERNAL_INSTR, 0, 0, 0, "external reset");

        drive_inputs(DEFAULT_MEM, 0, 0);
        check_fetch(DEFAULT_MEM, 0, default_word(0), 0, 0, 0, "disabled after reset release");
        check_edge(DEFAULT_MEM, 0, default_word(0), 0, 0, 0, "disabled hold");
        check_edge(DEFAULT_MEM, 0, default_word(0), 0, 0, 0, "consecutive disabled hold");
        drive_inputs(DEFAULT_MEM, 0, 1);
        check_fetch(DEFAULT_MEM, 0, default_word(0), 1, 0, 0, "enable current fetch");
        check_edge(DEFAULT_MEM, 4, default_word(1), 1, 0, 0, "first sequential update");
        check_edge(DEFAULT_MEM, 8, default_word(2), 1, 0, 0, "second sequential update");
        drive_inputs(DEFAULT_MEM, 0, 0);
        check_fetch(DEFAULT_MEM, 8, default_word(2), 0, 0, 0, "disable current fetch");
        check_edge(DEFAULT_MEM, 8, default_word(2), 0, 0, 0, "hold instruction and PC");
        check_edge(DEFAULT_MEM, 8, default_word(2), 0, 0, 0, "hold consecutive cycles");
        drive_inputs(DEFAULT_MEM, 0, 1);
        check_fetch(DEFAULT_MEM, 8, default_word(2), 1, 0, 0, "resume current fetch");
        check_edge(DEFAULT_MEM, 12, default_word(3), 1, 0, 0, "resume sequential update");

        // A reset asserted while the clock is high must not change the PC
        // until the next rising edge. It suppresses fetch_valid immediately.
        #1;
        rst[DEFAULT_MEM] = 1'b1;
        #1;
        check_fetch(DEFAULT_MEM, 12, default_word(3), 0, 0, 0, "reset while clock high");
        @(negedge clk);
        #1;
        check_fetch(DEFAULT_MEM, 12, default_word(3), 0, 0, 0, "reset at falling edge");
        check_edge(DEFAULT_MEM, 0, default_word(0), 0, 0, 0, "reset priority over fetch enable");

        // Fetch every word of the default 1-KiB image, including its zero
        // words. The last legal instruction may advance to the fault address.
        drive_inputs(DEFAULT_MEM, 0, 1);
        check_fetch(DEFAULT_MEM, 0, default_word(0), 1, 0, 0, "complete ROM scan start");
        for (integer index = 1; index < 256; index = index + 1)
            check_edge(DEFAULT_MEM, index * 32'd4, default_word(index), 1, 0, 0,
                       $sformatf("complete ROM scan word %0d", index));
        check_edge(DEFAULT_MEM, 32'h0000_0400, 0, 0, 1, 0, "first default range fault");
        drive_inputs(DEFAULT_MEM, 0, 0);
        check_fetch(DEFAULT_MEM, 32'h0000_0400, 0, 0, 1, 0, "fault independent of enable");
        check_edge(DEFAULT_MEM, 32'h0000_0400, 0, 0, 1, 1, "latch fault while disabled");
        drive_inputs(DEFAULT_MEM, 0, 1);
        check_fetch(DEFAULT_MEM, 32'h0000_0400, 0, 0, 1, 1, "re-enable after fault");
        check_edge(DEFAULT_MEM, 32'h0000_0400, 0, 0, 1, 1, "fault address held");
        drive_inputs(DEFAULT_MEM, 1, 1);
        check_fetch(DEFAULT_MEM, 32'h0000_0400, 0, 0, 1, 1, "halted reset pending");
        check_edge(DEFAULT_MEM, 0, default_word(0), 0, 0, 0, "reset clears fault stop");
        drive_inputs(DEFAULT_MEM, 0, 1);
        check_fetch(DEFAULT_MEM, 0, default_word(0), 1, 0, 0, "fetch after fault reset");
        check_edge(DEFAULT_MEM, 4, default_word(1), 1, 0, 0, "advance after fault reset");
        drive_inputs(DEFAULT_MEM, 1, 0);

        drive_inputs(RELOCATED_MEM, 0, 1);
        check_fetch(RELOCATED_MEM, 32'h0000_1000, 32'h1111_1111, 1, 0, 0, "relocated first word");
        check_edge(RELOCATED_MEM, 32'h0000_1004, 32'h2222_2222, 1, 0, 0, "relocated second word");
        check_edge(RELOCATED_MEM, 32'h0000_1008, 32'h3333_3333, 1, 0, 0, "relocated last word");
        check_edge(RELOCATED_MEM, 32'h0000_100C, 0, 0, 1, 0, "non-power-of-two boundary");
        check_edge(RELOCATED_MEM, 32'h0000_100C, 0, 0, 1, 1, "relocated stop");
        check_edge(RELOCATED_MEM, 32'h0000_100C, 0, 0, 1, 1, "relocated stopped hold");
        drive_inputs(RELOCATED_MEM, 1, 1);
        check_edge(RELOCATED_MEM, 32'h0000_1000, 32'h1111_1111, 0, 0, 0, "relocated recovery");
        drive_inputs(RELOCATED_MEM, 1, 0);

        drive_inputs(TOP_MEM, 0, 1);
        check_fetch(TOP_MEM, 32'hFFFF_FFF8, 32'h2222_2222, 1, 0, 0, "high reset offset");
        check_edge(TOP_MEM, 32'hFFFF_FFFC, 32'h3333_3333, 1, 0, 0, "last aligned 32-bit address");
        check_edge(TOP_MEM, 0, 0, 0, 1, 0, "32-bit PC wraps outside high ROM");
        check_edge(TOP_MEM, 0, 0, 0, 1, 1, "high ROM fault stop");
        drive_inputs(TOP_MEM, 1, 0);
        check_edge(TOP_MEM, 32'hFFFF_FFF8, 32'h2222_2222, 0, 0, 0, "high ROM reset recovery");

        drive_inputs(MISALIGNED_MEM, 0, 0);
        check_fetch(MISALIGNED_MEM, 32'h0000_1002, 0, 0, 1, 0, "misalignment with fetch disabled");
        check_edge(MISALIGNED_MEM, 32'h0000_1002, 0, 0, 1, 1, "misaligned address stops");
        drive_inputs(MISALIGNED_MEM, 0, 1);
        check_fetch(MISALIGNED_MEM, 32'h0000_1002, 0, 0, 1, 1, "misaligned re-enable");
        check_edge(MISALIGNED_MEM, 32'h0000_1002, 0, 0, 1, 1, "no advance on misalignment");
        drive_inputs(MISALIGNED_MEM, 1, 1);
        check_edge(MISALIGNED_MEM, 32'h0000_1002, 0, 0, 1, 0, "reset clears latched stop only");
        drive_inputs(MISALIGNED_MEM, 0, 1);
        check_fetch(MISALIGNED_MEM, 32'h0000_1002, 0, 0, 1, 0, "invalid vector still faults");
        check_edge(MISALIGNED_MEM, 32'h0000_1002, 0, 0, 1, 1, "invalid vector stops again");
        drive_inputs(MISALIGNED_MEM, 1, 0);

        drive_inputs(EXTERNAL_MEM, 0, 1);
        check_fetch(EXTERNAL_MEM, 0, EXTERNAL_INSTR, 1, 0, 0, "external interface fetch");
        check_edge(EXTERNAL_MEM, 4, EXTERNAL_INSTR, 1, 0, 0, "external interface advance");
        #1;
        external_fault = 1'b1;
        #1;
        check_fetch(EXTERNAL_MEM, 4, EXTERNAL_INSTR, 0, 1, 0, "external fault immediately invalidates fetch");
        @(negedge clk);
        #1;
        check_fetch(EXTERNAL_MEM, 4, EXTERNAL_INSTR, 0, 1, 0, "no latch at falling edge");
        check_edge(EXTERNAL_MEM, 4, EXTERNAL_INSTR, 0, 1, 1, "external fault latched");
        #1;
        external_fault = 1'b0;
        #1;
        check_fetch(EXTERNAL_MEM, 4, EXTERNAL_INSTR, 0, 0, 1, "stop persists after fault clears");
        check_edge(EXTERNAL_MEM, 4, EXTERNAL_INSTR, 0, 0, 1, "latched stop blocks next edge");
        drive_inputs(EXTERNAL_MEM, 1, 1);
        check_fetch(EXTERNAL_MEM, 4, EXTERNAL_INSTR, 0, 0, 1, "external reset pending");
        check_edge(EXTERNAL_MEM, 0, EXTERNAL_INSTR, 0, 0, 0, "external reset clears stop");
        drive_inputs(EXTERNAL_MEM, 0, 1);
        check_fetch(EXTERNAL_MEM, 0, EXTERNAL_INSTR, 1, 0, 0, "external fetch after reset");
        check_edge(EXTERNAL_MEM, 4, EXTERNAL_INSTR, 1, 0, 0, "external advance after reset");

        if (checks != 314)
            $fatal(1, "Expected 314 checks, executed %0d", checks);
        $display("PASS: all %0d instruction fetch checks passed.", checks);
        $finish;
    end
endmodule
