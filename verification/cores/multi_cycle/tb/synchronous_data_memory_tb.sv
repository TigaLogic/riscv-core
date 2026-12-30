`timescale 1ns/1ps

module synchronous_data_memory_tb;
    logic clk = 0;
    logic en = 0;
    logic [12:0] word_addr;
    logic [31:0] wdata;
    logic [3:0] wstrb = 0;
    wire [31:0] rdata, small_data;
    logic [31:0] previous, mdr;
    integer checks = 0;

    synchronous_data_memory #(.INIT_FILE("memory_edges.hex")) dut (
        .clk(clk), .en(en), .word_addr(word_addr),
        .wdata(wdata), .wstrb(wstrb), .rdata(rdata)
    );
    synchronous_data_memory #(.AW(2), .INIT_FILE("memory_small.hex")) tiny_ram (
        .clk(clk), .en(en), .word_addr(word_addr[1:0]),
        .wdata(wdata), .wstrb(wstrb), .rdata(small_data)
    );

    always #5 clk = ~clk;
    always @(posedge clk) mdr <= rdata;

    // Keep a byte-addressed reference to check all strobes independently.
    logic [7:0] model [0:32767];
    logic [7:0] tiny_model [0:15];
    logic [31:0] expected, expected_small;

    task automatic init_word(input integer index, input logic [31:0] value);
        for (integer i = 0; i < 4; i++)
            model[index*4+i] = value[i*8 +: 8];
    endtask

    task automatic access(input bit enable, input logic [12:0] index,
                          input logic [3:0] mask, input logic [31:0] value);
        integer base, tiny_base;
        begin
            @(negedge clk);
            en = enable;
            word_addr = index;
            wstrb = mask;
            wdata = value;
            base = index * 4;
            tiny_base = index[1:0] * 4;
            #1;
            if (checks > 0 && {rdata, small_data} !== {expected, expected_small})
                $fatal(1, "Asynchronous DMEM change at %h", index);
            previous = expected;
            // Sample old bytes before applying this write to either model.
            if (enable) begin
                for (integer i = 0; i < 4; i++) begin
                    expected[i*8 +: 8] = model[base+i];
                    expected_small[i*8 +: 8] = tiny_model[tiny_base+i];
                    if (mask[i]) begin
                        model[base+i] = value[i*8 +: 8];
                        tiny_model[tiny_base+i] = value[i*8 +: 8];
                    end
                end
            end
            @(posedge clk);
            #1;
            if (checks > 0 && mdr !== previous)
                $fatal(1, "MDR got %h expected %h", mdr, previous);
            if ({rdata, small_data} !== {expected, expected_small})
                $fatal(1, "cycle=%0d en=%b addr=%h mask=%b got=%h/%h expected=%h/%h",
                       checks, en, index, mask, rdata, small_data, expected, expected_small);
            checks++;
        end
    endtask

    initial begin
        if (dut.AW != 13 || tiny_ram.AW != 2) $fatal(1, "RAM depth configuration");
        init_word(0, 32'h01234567);
        init_word(1, 32'h89abcdef);
        init_word(4095, 32'h80000001);
        init_word(4096, 32'h7ffffffe);
        init_word(8190, 32'h55aa55aa);
        init_word(8191, 32'hdeadbeef);
        {tiny_model[3],tiny_model[2],tiny_model[1],tiny_model[0]} = 32'h00000013;
        {tiny_model[7],tiny_model[6],tiny_model[5],tiny_model[4]} = 32'h00108093;
        {tiny_model[11],tiny_model[10],tiny_model[9],tiny_model[8]} = 32'hff010113;
        {tiny_model[15],tiny_model[14],tiny_model[13],tiny_model[12]} = 32'h00100073;

        access(1, 0, 0, 0);
        access(1, 1, 0, 0);
        access(0, 8191, 15, 32'hffffffff);
        access(0, 4096, 0, 0);
        access(1, 8191, 0, 0);
        access(1, 8190, 0, 0);
        access(1, 4095, 0, 0);
        access(1, 4096, 0, 0);

        for (integer mask = 0; mask < 16; mask++) begin
            // Complement every byte so a prematurely forwarded lane is visible.
            access(1, 8191, 15, 32'h01234567);
            access(1, 8191, mask[3:0], 32'hfedcba98);
            access(1, 8191, 0, 0);
        end

        // Back-to-back stores to different addresses and repeated stores to one.
        access(1, 0, 15, 32'h12345678);
        access(1, 1, 15, 32'h87654321);
        access(1, 0, 2, 32'h0000ab00);
        access(1, 0, 8, 32'hcd000000);
        access(0, 1, 15, 0);
        access(1, 0, 0, 0);
        access(1, 1, 0, 0);
        access(1, 8191, 0, 0);
        if (checks != 64) $fatal(1, "Incomplete DMEM checks");
        $display("PASS: 64 synchronous DMEM cycles");
        $finish;
    end
endmodule
