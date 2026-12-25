`timescale 1ns/1ps

// Bind both OOC functional netlists to the 7-series simulation primitives.
module memory_netlist_tb;
    logic clk = 0;
    logic en = 0;
    logic [12:0] word_addr = 0;
    logic [31:0] wdata = 0;
    logic [3:0] wstrb = 0;
    wire [31:0] rom_data, ram_data;
    logic [31:0] image [0:8191];
    logic [31:0] expected;
    integer checks = 0;

    synchronous_instruction_memory rom (
        .clk(clk), .en(en), .word_addr(word_addr), .rdata(rom_data)
    );
    synchronous_data_memory ram (
        .clk(clk), .en(en), .word_addr(word_addr),
        .wdata(wdata), .wstrb(wstrb), .rdata(ram_data)
    );
    always #5 clk = ~clk;

    initial begin
        // Reproduce the Tcl stimulus independently of Vivado's temporary files.
        expected = 32'h1234_5678;
        for (integer i = 0; i < 8192; i++) begin
            expected = 32'd1664525 * expected + 32'd1013904223;
            image[i] = expected;
        end
        // Wait for the UNISIM global startup reset to release.
        #120;
        for (integer index = 0; index < 8192; index++) begin
            @(negedge clk);
            en = 1;
            word_addr = index[12:0];
            wdata = ~image[index];
            wstrb = 4'hf;
            @(posedge clk);
            #1;
            if (^image[index] === 1'bx || rom_data !== image[index])
                $fatal(1, "ROM initialization mismatch word=%h result=%h", word_addr, rom_data);
            checks++;
        end
        for (integer index = 8191; index >= 0; index--) begin
            @(negedge clk);
            word_addr = index[12:0];
            wstrb = 0;
            @(posedge clk);
            #1;
            if (ram_data !== ~image[index]) $fatal(1, "RAM alias at word %h", word_addr);
            checks++;
        end
        expected = ~image[0];
        for (integer mask = 0; mask < 16; mask++) begin
            @(negedge clk);
            wdata = ~expected;
            wstrb = mask[3:0];
            @(posedge clk);
            #1;
            if (ram_data !== expected) $fatal(1, "READ_FIRST mask=%h", wstrb);
            for (integer i = 0; i < 4; i++)
                if (mask[i]) expected[8*i +: 8] = wdata[8*i +: 8];
            @(negedge clk);
            wstrb = 0;
            @(posedge clk);
            #1;
            if (ram_data !== expected) $fatal(1, "Lane update mask=%h", mask);
            checks++;
        end
        @(negedge clk);
        en = 0;
        word_addr = 8191;
        wstrb = 4'hf;
        wdata = image[8191];
        @(posedge clk);
        #1;
        if (ram_data !== expected || rom_data !== image[0]) $fatal(1, "Disabled output changed");
        @(negedge clk);
        en = 1;
        wstrb = 0;
        @(posedge clk);
        #1;
        if (ram_data !== ~image[8191]) $fatal(1, "Disabled store changed memory");
        if (checks != 16400) $fatal(1, "Incomplete memory sweep");
        $display("PASS: memory netlists, 8192 ROM words, 8192 RAM words, 16 masks, disabled hold");
        $finish;
    end
endmodule
