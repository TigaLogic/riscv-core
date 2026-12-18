`timescale 1ns/1ps

// Read-only, byte-addressed instruction memory for an RV32IM single-cycle core.
// All legal reads are combinational; program contents are initialized at startup.
module instruction_memory #(
    parameter integer      DEPTH_WORDS = 256,
    parameter logic [31:0] BASE_ADDR   = 32'h0000_0000,
    parameter              INIT_FILE   = ""
) (
    input  logic [31:0] imem_addr,
    output logic [31:0] imem_rdata,
    output logic        imem_access_fault
);
    // DEPTH_WORDS=1 still needs a nonzero index width.
    localparam integer INDEX_WIDTH = (DEPTH_WORDS > 1) ?
                                      $clog2(DEPTH_WORDS) : 1;
    localparam logic [31:0] WORD_COUNT = DEPTH_WORDS;

    logic [31:0] rom [0:DEPTH_WORDS-1];
    logic [31:0] byte_offset;
    logic [31:0] word_offset;
    logic [INDEX_WIDTH-1:0] word_index;
    logic address_valid;

    // Static configuration checks are for simulation, not hardware.
`ifndef SYNTHESIS
    localparam logic [63:0] MEMORY_END =
        {32'b0, BASE_ADDR} + (64'd4 * DEPTH_WORDS);
    initial begin
        if (DEPTH_WORDS < 1)
            $fatal(1, "IMEM DEPTH_WORDS must be positive");
        if (BASE_ADDR[1:0] != 2'b00)
            $fatal(1, "IMEM BASE_ADDR must be 4-byte aligned");
        if (MEMORY_END > 64'h0000_0001_0000_0000)
            $fatal(1, "IMEM range must not wrap past 32-bit address space");
    end
`endif

    // Fill unused words with an invalid instruction (zero), then load the
    // optional hex image. This is FPGA/simulation-style ROM initialization.
    integer i;
    initial begin
        for (i = 0; i < DEPTH_WORDS; i = i + 1)
            rom[i] = 32'h0000_0000;
        if (INIT_FILE != "")
            $readmemh(INIT_FILE, rom);
    end

    assign byte_offset = imem_addr - BASE_ADDR;
    assign word_offset = byte_offset >> 2;
    assign word_index  = word_offset[INDEX_WIDTH-1:0];

    // Compare the full unsigned offset before using the truncated ROM index.
    assign address_valid = (imem_addr[1:0] == 2'b00) &&
                           (imem_addr >= BASE_ADDR) &&
                           (word_offset < WORD_COUNT);

    always_comb begin

        // Safe default: do not expose an aliased ROM word on an invalid access.
        imem_rdata        = 32'h0000_0000;
        imem_access_fault = 1'b1;

        if (address_valid) begin
            imem_rdata        = rom[word_index];
            imem_access_fault = 1'b0;
        end
    end
endmodule
