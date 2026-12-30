`timescale 1ns/1ps

module synchronous_data_memory #(
    parameter integer AW = control_pkg::DMEM_ADDR_WIDTH,
    parameter INIT_FILE = ""
) (
    input logic clk, en,
    input logic [AW-1:0] word_addr,
    input logic [31:0] wdata,
    input logic [3:0] wstrb,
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

    (* ram_style = "block" *) logic [31:0] mem [0:DEPTH-1];

    // CPU reset leaves memory contents intact. Only the image defines initial data.
    initial begin
        if (INIT_FILE != "")
            $readmemh(INIT_FILE, mem);
    end

    always @(posedge clk) begin
        if (en) begin
            rdata <= mem[word_addr];
            // Nonblocking updates return the pre-write word on every store.
            for (integer lane = 0; lane < 4; lane++) begin
                if (wstrb[lane])
                    mem[word_addr][8*lane +: 8] <= wdata[8*lane +: 8];
            end
        end
    end
endmodule
