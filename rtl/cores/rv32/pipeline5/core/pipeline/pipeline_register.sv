`timescale 1ns/1ps

// One elastic slot. Flush cancels the resident and incoming instructions.
module pipeline_register #(
    parameter integer WIDTH = 64
) (
    input  logic clk, rst_n, flush,
    input  logic in_valid,
    output logic in_ready,
    input  logic [WIDTH-1:0] in_data,
    output logic out_valid,
    input  logic out_ready,
    output logic [WIDTH-1:0] out_data
);
    logic occupied;
    assign in_ready = rst_n && !flush && (!occupied || out_ready);
    assign out_valid = rst_n && !flush && occupied;

    always_ff @(posedge clk) begin
        if (!rst_n || flush)
            occupied <= 1'b0;
        else if (in_ready)
            occupied <= in_valid;

        // Payload is meaningful only while valid.
        if (in_ready && in_valid)
            out_data <= in_data;
    end
endmodule
