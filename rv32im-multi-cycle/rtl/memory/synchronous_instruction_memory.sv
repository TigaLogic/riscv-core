`timescale 1ns/1ps

module synchronous_instruction_memory #(
    parameter integer AW = control_pkg::IMEM_ADDR_WIDTH,
    parameter INIT_FILE = ""
) (
    input logic clk, en,
    input logic [AW-1:0] word_addr,
    output logic [31:0] rdata
);
    // A byte address has at most 30 word-index bits in RV32.
    localparam integer DEPTH = (AW >= 1 && AW <= 30) ? (1 << AW) : 1;
`ifndef SYNTHESIS
    initial begin
        if (AW < 1 || AW > 30)
            $fatal(1, "AW must be in [1, 30]");
    end
`endif

    (* rom_style = "block" *) logic [31:0] mem [0:DEPTH-1];

    // CPU reset leaves memory contents intact. Only the image defines initial data.
    initial begin
        if (INIT_FILE != "")
            $readmemh(INIT_FILE, mem);
    end

    always @(posedge clk) begin
        if (en) begin
            rdata <= mem[word_addr];
        end
    end
endmodule
