`timescale 1ns/1ps

// Local synchronous RAM port. The core checks byte addresses before issue.
module data_memory_adapter #(
    parameter logic [31:0] DMEM_BASE = 32'h0001_0000,
    parameter integer DMEM_ADDR_WIDTH = 13,
    parameter INIT_FILE = ""
) (
    input  logic clk, rst_n,
    input  logic req_valid,
    output logic req_ready,
    input  logic [31:0] req_addr, req_wdata,
    input  logic [3:0] req_wstrb,
    output logic rsp_valid,
    input  logic rsp_ready,
    output logic [31:0] rsp_rdata
);
    wire [31:0] offset = req_addr - DMEM_BASE;
    logic occupied;
    assign req_ready = rst_n && (!occupied || rsp_ready);
    assign rsp_valid = rst_n && occupied;
    wire enable = req_valid && req_ready;

    // A disabled RAM holds its registered output, including during WB stalls.
    synchronous_data_memory #(.AW(DMEM_ADDR_WIDTH), .INIT_FILE(INIT_FILE)) ram (
        .clk(clk), .en(enable), .word_addr(offset[DMEM_ADDR_WIDTH+1:2]),
        .wdata(req_wdata), .wstrb(req_wstrb), .rdata(rsp_rdata)
    );
    always_ff @(posedge clk) begin
        if (!rst_n)
            occupied <= 1'b0;
        else if (req_ready)
            occupied <= req_valid;
    end
endmodule
