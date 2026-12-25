`timescale 1ns/1ps

module synchronous_instruction_memory_tb;
    logic clk = 0;
    logic en = 0;
    logic [12:0] word_addr;
    wire [31:0] rdata, small_data;
    logic [31:0] previous, previous_small, ir;
    integer checks = 0;

    synchronous_instruction_memory #(.INIT_FILE("memory_edges.hex")) dut (
        .clk(clk), .en(en), .word_addr(word_addr), .rdata(rdata)
    );
    synchronous_instruction_memory #(.AW(2), .INIT_FILE("memory_small.hex")) tiny_rom (
        .clk(clk), .en(en), .word_addr(word_addr[1:0]), .rdata(small_data)
    );

    always #5 clk = ~clk;
    // Model the separate instruction capture register at the receiving edge.
    always @(posedge clk) ir <= rdata;

    task automatic fetch(input bit enable, input logic [12:0] index,
                         input logic [31:0] expected, expected_small);
        begin
            @(negedge clk);
            en = enable;
            word_addr = index;
            #1;
            if (checks > 0 && {rdata, small_data} !== {previous, previous_small})
                $fatal(1, "Asynchronous ROM change at %h", index);
            @(posedge clk);
            #1;
            if (checks > 0 && ir !== previous)
                $fatal(1, "Capture got %h instead of previous output %h", ir, previous);
            if ({rdata, small_data} !== {expected, expected_small})
                $fatal(1, "en=%b index=%h got=%h/%h expected=%h/%h",
                       en, index, rdata, small_data, expected, expected_small);
            previous = expected;
            previous_small = expected_small;
            checks++;
        end
    endtask

    initial begin
        if (dut.AW != 13 || tiny_rom.AW != 2) $fatal(1, "ROM depth configuration");
        fetch(1, 13'h0000, 32'h01234567, 32'h00000013);
        fetch(1, 13'h0001, 32'h89abcdef, 32'h00108093);
        fetch(0, 13'h1fff, 32'h89abcdef, 32'h00108093);
        fetch(0, 13'h0102, 32'h89abcdef, 32'h00108093);
        fetch(1, 13'h1ffe, 32'h55aa55aa, 32'hff010113);
        fetch(1, 13'h1fff, 32'hdeadbeef, 32'h00100073);
        fetch(1, 13'h0fff, 32'h80000001, 32'h00100073);
        fetch(1, 13'h1000, 32'h7ffffffe, 32'h00000013);
        fetch(1, 13'h0000, 32'h01234567, 32'h00000013);
        fetch(0, 13'h1fff, 32'h01234567, 32'h00000013);
        if (checks != 10) $fatal(1, "Incomplete IMEM checks");
        $display("PASS: 10 synchronous IMEM cycles");
        $finish;
    end
endmodule
