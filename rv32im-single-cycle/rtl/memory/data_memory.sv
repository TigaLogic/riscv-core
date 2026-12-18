`timescale 1ns/1ps

// Byte-addressed RV32 data memory with asynchronous read and byte strobes.
module data_memory #(
    parameter integer      DEPTH_WORDS = 256,
    parameter logic [31:0] BASE_ADDR   = 32'h0000_0000
) (
    input  logic        clk,
    input  logic [31:0] dmem_addr,
    input  logic        dmem_ren,
    input  logic        dmem_wen,
    input  logic [31:0] dmem_wdata,
    input  logic [3:0]  dmem_wstrb,
    output logic [31:0] dmem_rdata,
    output logic        dmem_access_fault
);
    localparam integer INDEX_WIDTH = (DEPTH_WORDS > 1) ?
                                      $clog2(DEPTH_WORDS) : 1;
    localparam logic [31:0] WORD_COUNT = DEPTH_WORDS;

    logic [31:0] mem [0:DEPTH_WORDS-1];
    logic [31:0] byte_offset, word_offset;
    logic [INDEX_WIDTH-1:0] word_index;
    logic address_valid;

`ifndef SYNTHESIS
    localparam logic [63:0] MEMORY_END =
        {32'b0, BASE_ADDR} + (64'd4 * DEPTH_WORDS);
    initial begin
        if (DEPTH_WORDS < 1)
            $fatal(1, "DMEM DEPTH_WORDS must be positive");
        if (BASE_ADDR[1:0] != 2'b00)
            $fatal(1, "DMEM BASE_ADDR must be 4-byte aligned");
        if (MEMORY_END > 64'h0000_0001_0000_0000)
            $fatal(1, "DMEM range must not wrap past 32-bit address space");
    end
`endif

    assign byte_offset = dmem_addr - BASE_ADDR;
    assign word_offset = byte_offset >> 2;
    assign word_index = word_offset[INDEX_WIDTH-1:0];

    // Check the full unsigned address/offset before accessing the array.
    // The LSU handles alignment and selects byte lanes using the address.
    assign address_valid = (dmem_addr >= BASE_ADDR) &&
                           (word_offset < WORD_COUNT);

    always_comb begin
        dmem_rdata = 32'b0;
        dmem_access_fault = 1'b1;
        if (address_valid) begin
            dmem_access_fault = 1'b0;
            if (dmem_ren)
                dmem_rdata = mem[word_index];
        end
    end

    // No bulk reset or initialization. Each asserted strobe replaces
    // the corresponding little-endian byte on the rising clock edge.
    always_ff @(posedge clk) begin
        if (dmem_wen && address_valid) begin
            for (integer lane = 0; lane < 4; lane = lane + 1)
                if (dmem_wstrb[lane])
                    mem[word_index][8*lane +: 8] <= dmem_wdata[8*lane +: 8];
        end
    end
endmodule
