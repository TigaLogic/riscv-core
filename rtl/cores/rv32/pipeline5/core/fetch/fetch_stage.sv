`timescale 1ns/1ps

// Two credits cover both outstanding reads and buffered instructions.
// The memory returns exactly one ordered response per accepted request.
module fetch_stage #(
    parameter logic [31:0] RESET_PC = 32'b0
) (
    input  logic clk, rst_n,
    input  logic redirect_valid,
    input  logic [31:0] redirect_pc,
    output logic req_valid,
    input  logic req_ready,
    output logic [31:0] req_pc,
    input  logic rsp_valid,
    output logic rsp_ready,
    input  logic [31:0] rsp_instr,
    input  logic rsp_error,
    output logic out_valid,
    input  logic out_ready,
    output logic [31:0] out_pc, out_instr,
    output logic out_error
);
    logic [31:0] next_pc, held_pc;
    logic held, held_stale;
    logic [1:0] pending, buffered, stale;
    logic [31:0] pc [0:1];
    logic [32:0] response [0:1];
    logic head, tail, fill;

    assign out_valid = rst_n && !redirect_valid && buffered != 0;
    assign out_pc = pc[head];
    assign {out_error, out_instr} = response[head];
    wire pop = out_valid && out_ready;
    assign req_valid = rst_n && (held || (!redirect_valid &&
                       (pending + buffered < 2 || pop)));
    assign req_pc = held ? held_pc : next_pc;
    wire issue = req_valid && req_ready;
    assign rsp_ready = rst_n && pending != 0;
    wire receive = rsp_valid && rsp_ready;
    wire discard = held && held_stale;
    wire enqueue = issue && !discard && !redirect_valid;
    wire capture = receive && stale == 0 && !redirect_valid;
    wire [1:0] pending_next = pending + issue - receive;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            next_pc <= RESET_PC;
            held <= 0;
            held_stale <= 0;
            pending <= 0;
            stale <= 0;
            buffered <= 0;
            head <= 0;
            tail <= 0;
            fill <= 0;
        end else begin
            pending <= pending_next;
            held <= req_valid && !req_ready;
            if (req_valid && !req_ready)
                held_pc <= req_pc;

            if (redirect_valid) begin
                // Even a previously stalled request accepted now is obsolete.
                next_pc <= redirect_pc;
                held_stale <= req_valid && !req_ready;
                stale <= pending_next;
                buffered <= 0;
                head <= 0;
                tail <= 0;
                fill <= 0;
            end else begin
                if (issue)
                    held_stale <= 0;
                if (enqueue) begin
                    pc[tail] <= req_pc;
                    tail <= !tail;
                    next_pc <= req_pc + 32'd4;
                end
                if (receive && stale != 0)
                    stale <= stale - 1'b1;
                if (issue && discard)
                    stale <= stale + 1'b1 - receive;
                if (capture) begin
                    response[fill] <= {rsp_error, rsp_instr};
                    fill <= !fill;
                end
                buffered <= buffered + capture - pop;
                if (pop)
                    head <= !head;
            end
        end
    end
endmodule
