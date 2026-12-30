`timescale 1ns/1ps

module data_memory_tb;
    localparam integer DEFAULT_MEM = 0;
    localparam integer RELOCATED_MEM = 1;
    localparam integer TOP_MEM = 2;
    localparam integer HIGH_MEM = 3;

    logic clk = 1'b0;
    logic [31:0] dmem_addr [0:3];
    logic [3:0] dmem_ren, dmem_wen;
    logic [31:0] dmem_wdata [0:3];
    logic [3:0] dmem_wstrb [0:3];
    wire [31:0] dmem_rdata [0:3];
    wire [3:0] dmem_access_fault;

    // Byte-oriented reference, independent of the DUT's truncated word index.
    logic [7:0] expected_bytes [0:3][0:1023];
    integer checks = 0;

    data_memory dut (
        .clk(clk), .dmem_addr(dmem_addr[DEFAULT_MEM]),
        .dmem_ren(dmem_ren[DEFAULT_MEM]), .dmem_wen(dmem_wen[DEFAULT_MEM]),
        .dmem_wdata(dmem_wdata[DEFAULT_MEM]), .dmem_wstrb(dmem_wstrb[DEFAULT_MEM]),
        .dmem_rdata(dmem_rdata[DEFAULT_MEM]), .dmem_access_fault(dmem_access_fault[DEFAULT_MEM])
    );
    data_memory #(.DEPTH_WORDS(3), .BASE_ADDR(32'h0000_1000)) dut_relocated (
        .clk(clk), .dmem_addr(dmem_addr[RELOCATED_MEM]),
        .dmem_ren(dmem_ren[RELOCATED_MEM]), .dmem_wen(dmem_wen[RELOCATED_MEM]),
        .dmem_wdata(dmem_wdata[RELOCATED_MEM]), .dmem_wstrb(dmem_wstrb[RELOCATED_MEM]),
        .dmem_rdata(dmem_rdata[RELOCATED_MEM]), .dmem_access_fault(dmem_access_fault[RELOCATED_MEM])
    );
    data_memory #(.DEPTH_WORDS(1), .BASE_ADDR(32'hffff_fffc)) dut_top (
        .clk(clk), .dmem_addr(dmem_addr[TOP_MEM]),
        .dmem_ren(dmem_ren[TOP_MEM]), .dmem_wen(dmem_wen[TOP_MEM]),
        .dmem_wdata(dmem_wdata[TOP_MEM]), .dmem_wstrb(dmem_wstrb[TOP_MEM]),
        .dmem_rdata(dmem_rdata[TOP_MEM]), .dmem_access_fault(dmem_access_fault[TOP_MEM])
    );
    data_memory #(.DEPTH_WORDS(5), .BASE_ADDR(32'h8000_0004)) dut_high (
        .clk(clk), .dmem_addr(dmem_addr[HIGH_MEM]),
        .dmem_ren(dmem_ren[HIGH_MEM]), .dmem_wen(dmem_wen[HIGH_MEM]),
        .dmem_wdata(dmem_wdata[HIGH_MEM]), .dmem_wstrb(dmem_wstrb[HIGH_MEM]),
        .dmem_rdata(dmem_rdata[HIGH_MEM]), .dmem_access_fault(dmem_access_fault[HIGH_MEM])
    );

    function automatic logic [31:0] base(input integer config_id);
        case (config_id)
            DEFAULT_MEM:   return 32'h0000_0000;
            RELOCATED_MEM: return 32'h0000_1000;
            TOP_MEM:       return 32'hffff_fffc;
            HIGH_MEM:      return 32'h8000_0004;
            default:       return 'x;
        endcase
    endfunction

    function automatic integer capacity(input integer config_id);
        case (config_id)
            DEFAULT_MEM:   return 1024;
            RELOCATED_MEM: return 12;
            TOP_MEM:       return 4;
            HIGH_MEM:      return 20;
            default:       return 0;
        endcase
    endfunction

    function automatic logic valid_address(input integer config_id, input logic [31:0] addr);
        logic [63:0] lower, upper, extended_addr;
        lower = {32'b0, base(config_id)};
        upper = lower + capacity(config_id);
        extended_addr = {32'b0, addr};
        valid_address = 1'b0;
        if (extended_addr >= lower && extended_addr < upper)
            valid_address = 1'b1;
    endfunction

    function automatic integer first_byte(input integer config_id, input logic [31:0] addr);
        return (addr - base(config_id)) & 32'hffff_fffc;
    endfunction

    task automatic drive(
        input integer config_id,
        input logic [31:0] addr,
        input logic ren, wen,
        input logic [31:0] data,
        input logic [3:0] strobe
    );
        dmem_ren = '0;
        dmem_wen = '0;
        dmem_addr[config_id] = addr;
        dmem_wdata[config_id] = data;
        dmem_wstrb[config_id] = strobe;
        dmem_ren[config_id] = ren;
        dmem_wen[config_id] = wen;
    endtask

    task automatic check(input integer config_id, input string label_text);
        logic [31:0] expected_data;
        logic expected_fault;
        integer offset;
        expected_data = 0;
        expected_fault = !valid_address(config_id, dmem_addr[config_id]);
        if (!expected_fault && dmem_ren[config_id]) begin
            offset = first_byte(config_id, dmem_addr[config_id]);
            for (integer lane = 0; lane < 4; lane = lane + 1)
                expected_data[8*lane +: 8] = expected_bytes[config_id][offset + lane];
        end
        checks = checks + 1;
        if ({dmem_rdata[config_id], dmem_access_fault[config_id]} !== {expected_data, expected_fault})
            $fatal(1, "FAIL %0d %s cfg=%0d addr=%h expected=%h/%b actual=%h/%b",
                   checks, label_text, config_id, dmem_addr[config_id], expected_data, expected_fault,
                   dmem_rdata[config_id], dmem_access_fault[config_id]);
        $display("PASS %04d: %s cfg=%0d clk=%b addr=%h ren=%b wen=%b wdata=%h strb=%b rdata=%h fault=%b",
                 checks, label_text, config_id, clk, dmem_addr[config_id], dmem_ren[config_id],
                 dmem_wen[config_id], dmem_wdata[config_id], dmem_wstrb[config_id],
                 dmem_rdata[config_id], dmem_access_fault[config_id]);
    endtask

    // Each write cycle checks before and after the rising edge, then changes
    // write data while the clock is high and checks that the falling edge
    // does not update memory.
    task automatic cycle(
        input integer config_id,
        input logic [31:0] addr,
        input logic ren, wen,
        input logic [31:0] data,
        input logic [3:0] strobe,
        input string label_text
    );
        integer offset;
        drive(config_id, addr, ren, wen, data, strobe);
        #1;
        check(config_id, {label_text, " before rising edge"});
        clk = 1'b1;
        if (wen && valid_address(config_id, addr)) begin
            offset = first_byte(config_id, addr);
            for (integer lane = 0; lane < 4; lane = lane + 1)
                if (strobe[lane])
                    expected_bytes[config_id][offset + lane] = data[8*lane +: 8];
        end
        #1;
        check(config_id, {label_text, " after rising edge"});
        dmem_wdata[config_id] = ~data;
        #1;
        check(config_id, {label_text, " changed data clock high"});
        clk = 1'b0;
        #1;
        check(config_id, {label_text, " after falling edge"});
    endtask

    task automatic read_check(
        input integer config_id,
        input logic [31:0] addr,
        input string label_text
    );
        drive(config_id, addr, 1, 0, 32'b0, 4'b0000);
        #1;
        check(config_id, label_text);
    endtask

    task automatic invalid_address_cycles(
        input integer config_id,
        input logic [31:0] addr
    );
        for (integer en = 0; en < 4; en = en + 1)
            cycle(config_id, addr, en[0], en[1], 32'hdead_beef, 4'b1111,
                  "invalid address enable matrix");
    endtask

    initial begin
        #100000;
        $fatal(1, "Data memory testbench timed out");
    end

    initial begin
        if ($test$plusargs("dump")) begin
            $dumpfile("data_memory_tb.vcd");
            $dumpvars(0, data_memory_tb);
        end

        dmem_ren = '0;
        dmem_wen = '0;
        for (integer config_id = 0; config_id < 4; config_id = config_id + 1) begin
            dmem_addr[config_id] = base(config_id);
            dmem_wdata[config_id] = 0;
            dmem_wstrb[config_id] = 0;
        end

        // Initialize every byte using the write interface. Read is disabled
        // while words still have unspecified contents.
        for (integer config_id = 0; config_id < 4; config_id = config_id + 1)
            for (integer offset = 0; offset < capacity(config_id); offset = offset + 4)
                cycle(config_id, base(config_id) + offset, 0, 1,
                      32'h1357_9bdf ^ (offset * 32'h0101_0101) ^ config_id,
                      4'b1111, "initialize word");

        // Every byte address selects its containing word (no alignment trap).
        for (integer config_id = 0; config_id < 4; config_id = config_id + 1)
            for (integer offset = 0; offset < capacity(config_id); offset = offset + 1)
                read_check(config_id, base(config_id) + offset, "all byte addresses");

        // Exhaust every strobe, including discontiguous and zero strobes.
        for (integer strobe = 0; strobe < 16; strobe = strobe + 1)
            cycle(DEFAULT_MEM, 32'h20, 1, 1,
                  32'h1020_3040 ^ (strobe * 32'h1111_1111), strobe[3:0],
                  "all strobe masks");

        cycle(DEFAULT_MEM, 32'h40, 1, 1, 32'h4433_2211, 4'b1111, "word write");
        for (integer lane = 0; lane < 4; lane = lane + 1)
            cycle(DEFAULT_MEM, 32'h40 + lane, 1, 1,
                  (32'h0000_00a0 + lane) << (8*lane), 4'b0001 << lane, "byte write");
        cycle(DEFAULT_MEM, 32'h40, 1, 1, 32'h0000_cafe, 4'b0011, "low halfword");
        cycle(DEFAULT_MEM, 32'h42, 1, 1, 32'hbabe_0000, 4'b1100, "high halfword");
        cycle(DEFAULT_MEM, 32'h43, 1, 1, 32'h0102_0304, 4'b1111, "lane mapping independent of low address");
        cycle(RELOCATED_MEM, 32'h100b, 1, 1, 32'hab00_0000, 4'b1000, "relocated last byte");
        cycle(TOP_MEM, 32'hffff_ffff, 1, 1, 32'hcd00_0000, 4'b1000, "last address-space byte");
        cycle(HIGH_MEM, 32'h8000_0016, 1, 1, 32'h1234_0000, 4'b1100, "high base last halfword");

        for (integer en = 0; en < 4; en = en + 1) begin
            cycle(DEFAULT_MEM, 32'h3fc, en[0], en[1], 32'h2468_ace0 + en,
                  4'b1111, "legal address enable matrix");
            read_check(DEFAULT_MEM, 32'h3ff, "read back after enable matrix");
        end

        // Fault remains valid for every enable combination, and none of
        // these out-of-range writes may alias an in-range word.
        invalid_address_cycles(DEFAULT_MEM, 32'h0000_0400);
        invalid_address_cycles(DEFAULT_MEM, 32'h0000_0403);
        invalid_address_cycles(DEFAULT_MEM, 32'h8000_0000);
        invalid_address_cycles(DEFAULT_MEM, 32'hffff_fffc);
        invalid_address_cycles(RELOCATED_MEM, 32'h0000_0fff);
        invalid_address_cycles(RELOCATED_MEM, 32'h0000_100c);
        invalid_address_cycles(RELOCATED_MEM, 32'h0000_1010);
        invalid_address_cycles(RELOCATED_MEM, 32'h0000_0000);
        invalid_address_cycles(TOP_MEM, 32'hffff_fffb);
        invalid_address_cycles(TOP_MEM, 32'h0000_0000);
        invalid_address_cycles(TOP_MEM, 32'hffff_fff0);
        invalid_address_cycles(HIGH_MEM, 32'h8000_0003);
        invalid_address_cycles(HIGH_MEM, 32'h8000_0018);
        invalid_address_cycles(HIGH_MEM, 32'h8000_0024);
        invalid_address_cycles(HIGH_MEM, 32'h0000_0004);

        // Check every stored word again after disabled and invalid writes.
        for (integer config_id = 0; config_id < 4; config_id = config_id + 1)
            for (integer offset = 0; offset < capacity(config_id); offset = offset + 4)
                read_check(config_id, base(config_id) + offset, "final readback");

        $display("PASS: all %0d data memory checks passed.", checks);
        $finish;
    end
endmodule
