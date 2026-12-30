`timescale 1ns/1ps

// EX supplies a single accepted redirect event to both IF and this boundary.
// Drain IF/ID without replacing it, and suppress the younger ID/EX enqueue.
// The redirecting token still needs the ID/EX output handshake on this edge.
module branch_flush (
    input  logic redirect_valid, stop, memory_valid, memory_fault,
    output logic cancel_ex,
    input  logic fetch_valid, id_hold, id_ready, decode_valid,
    output logic slot_fetch_valid, slot_id_hold, slot_id_ready, slot_decode_valid
);
    // A MEM fault will only assert WB stop next cycle. It already outranks
    // a younger EX jump, even if WB is currently backpressured.
    assign cancel_ex = stop || (memory_valid && memory_fault);
    wire kill_young = cancel_ex || redirect_valid;
    assign slot_fetch_valid = fetch_valid && !kill_young;
    assign slot_id_hold = id_hold && !kill_young;
    assign slot_id_ready = id_ready || kill_young;
    assign slot_decode_valid = decode_valid && !kill_young;
endmodule
