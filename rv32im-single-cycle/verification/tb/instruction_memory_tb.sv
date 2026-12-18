`timescale 1ns/1ps

module instruction_memory_tb;
    logic [31:0] addr, data;
    logic fault;

    logic [31:0] small_addr, small_data;
    logic small_fault;

    logic [31:0] top_addr, top_data;
    logic top_fault;

    logic [31:0] sparse_addr, sparse_data;
    logic sparse_fault;

    integer checks = 0;

    instruction_memory #(
        .DEPTH_WORDS(256),
        .BASE_ADDR(32'h0000_0000),
        .INIT_FILE("verification/data/imem_test.hex")
    ) dut (
        .imem_addr(addr), .imem_rdata(data), .imem_access_fault(fault)
    );

    // A relocated, non-power-of-two memory detects aliasing and underflow.
    instruction_memory #(
        .DEPTH_WORDS(3),
        .BASE_ADDR(32'h0000_1000),
        .INIT_FILE("verification/data/imem_small_test.hex")
    ) dut_small (
        .imem_addr(small_addr),
        .imem_rdata(small_data),
        .imem_access_fault(small_fault)
    );

    // Single-word memory ending exactly at the 32-bit address boundary.
    instruction_memory #(
        .DEPTH_WORDS(1),
        .BASE_ADDR(32'hFFFF_FFFC)
    ) dut_top (
        .imem_addr(top_addr), .imem_rdata(top_data),
        .imem_access_fault(top_fault)
    );

    // High unsigned base with sparse initialization and non-power-of-two depth.
    instruction_memory #(
        .DEPTH_WORDS(5),
        .BASE_ADDR(32'h8000_0004),
        .INIT_FILE("verification/data/imem_sparse_test.hex")
    ) dut_sparse (
        .imem_addr(sparse_addr), .imem_rdata(sparse_data),
        .imem_access_fault(sparse_fault)
    );

    task automatic check(
        input integer instance_id,
        input logic [31:0] test_addr,
        input logic [31:0] expected_data,
        input logic expected_fault,
        input string description
    );
        logic [31:0] actual_data;
        logic actual_fault;
        begin
            case (instance_id)
                0: addr       = test_addr;
                1: small_addr = test_addr;
                2: top_addr   = test_addr;
                3: sparse_addr = test_addr;
                default: $fatal(1, "Unknown DUT instance");
            endcase

            // Allow combinational propagation; there is no clock.
            #1;
            case (instance_id)
                0: begin actual_data = data;       actual_fault = fault;       end
                1: begin actual_data = small_data; actual_fault = small_fault; end
                2: begin actual_data = top_data;   actual_fault = top_fault;   end
                3: begin actual_data = sparse_data; actual_fault = sparse_fault; end
                default: $fatal(1, "Unknown DUT instance");
            endcase

            if (actual_data !== expected_data ||
                actual_fault !== expected_fault)
                $fatal(1, "%s addr=%h expected=%h/%b got=%h/%b",
                       description, test_addr, expected_data, expected_fault,
                       actual_data, actual_fault);
            checks = checks + 1;
            $display("PASS %02d: %s (addr=%h data=%h fault=%b)",
                     checks, description, test_addr, actual_data, actual_fault);
        end
    endtask

    initial begin
        addr       = 32'h0000_0000;
        small_addr = 32'h0000_1000;
        top_addr   = 32'hFFFF_FFFC;
        sparse_addr = 32'h8000_0004;

        if ($test$plusargs("dump")) begin
            $dumpfile("build/imem_tb.vcd");
            $dumpvars(0, instruction_memory_tb);
        end

        // Sequential fetches including one M-extension instruction.
        check(0, 32'h0000_0000, 32'h00500093, 0, "first word");
        check(0, 32'h0000_0004, 32'h00300113, 0, "second word");
        check(0, 32'h0000_0008, 32'h002081B3, 0, "ADD instruction");
        check(0, 32'h0000_000C, 32'h02208233, 0, "MUL instruction");
        check(0, 32'h0000_0010, 32'h00100073, 0, "EBREAK instruction");
        check(0, 32'h0000_0014, 32'h00000000, 0, "valid zero word");
        check(0, 32'h0000_03FC, 32'h00000013, 0, "last legal word");

        // All low-bit misalignment patterns, then range faults.
        check(0, 32'h0000_0001, 32'h00000000, 1, "misalignment +1");
        check(0, 32'h0000_0002, 32'h00000000, 1, "misalignment +2");
        check(0, 32'h0000_0003, 32'h00000000, 1, "misalignment +3");
        check(0, 32'h0000_03FF, 32'h00000000, 1, "last byte not aligned");
        check(0, 32'h0000_0400, 32'h00000000, 1, "first out-of-range word");
        check(0, 32'h0000_0800, 32'h00000000, 1, "no index alias");
        check(0, 32'hFFFF_FFFC, 32'h00000000, 1, "high-address fault");
        check(0, 32'h0000_0000, 32'h00500093, 0, "recovery after fault");

        // Nonzero base with a depth that is not a power of two.
        check(1, 32'h0000_0FFC, 32'h00000000, 1, "below base");
        check(1, 32'h0000_1000, 32'h11111111, 0, "relocated first word");
        check(1, 32'h0000_1004, 32'h22222222, 0, "relocated middle word");
        check(1, 32'h0000_1008, 32'h33333333, 0, "relocated last word");
        check(1, 32'h0000_100C, 32'h00000000, 1, "non-power-of-two boundary");
        check(1, 32'h0000_1002, 32'h00000000, 1, "relocated misalignment");
        check(1, 32'h0000_1010, 32'h00000000, 1, "relocated alias rejected");

        // The final legal word and non-wrapping address range.
        check(2, 32'hFFFF_FFF8, 32'h00000000, 1, "top memory below base");
        check(2, 32'hFFFF_FFFC, 32'h00000000, 0, "one-word memory");
        check(2, 32'hFFFF_FFFF, 32'h00000000, 1, "top memory misalignment");
        check(2, 32'h0000_0000, 32'h00000000, 1, "address wrap rejected");

        // Sparse image leaves words 2 and 3 uninitialized by the file.
        // The upper-half byte addresses must be interpreted as unsigned.
        check(3, 32'h8000_0000, 32'h00000000, 1, "high base underflow");
        check(3, 32'h0000_0000, 32'h00000000, 1, "low unsigned address rejected");
        check(3, 32'h8000_0004, 32'h89ABCDEF, 0, "sparse first word");
        check(3, 32'h8000_0008, 32'h12345678, 0, "sparse second word");
        check(3, 32'h8000_000C, 32'h00000000, 0, "sparse zero fill word 2");
        check(3, 32'h8000_0010, 32'h00000000, 0, "sparse zero fill word 3");
        check(3, 32'h8000_0014, 32'hFEDCBA98, 0, "sparse last word");
        check(3, 32'h8000_0018, 32'h00000000, 1, "sparse upper bound");
        check(3, 32'h8000_0024, 32'h00000000, 1, "sparse truncated-index alias");
        check(3, 32'h8000_0015, 32'h00000000, 1, "sparse misalignment +1");
        check(3, 32'h8000_0016, 32'h00000000, 1, "sparse misalignment +2");
        check(3, 32'h8000_0017, 32'h00000000, 1, "sparse misalignment +3");
        check(3, 32'hFFFF_FFFC, 32'h00000000, 1, "sparse high out-of-range");
        check(3, 32'h8000_0014, 32'hFEDCBA98, 0, "sparse recovery after fault");

        if (checks != 40)
            $fatal(1, "Expected 40 checks, executed %0d", checks);
        $display("PASS: all %0d IMEM checks passed.", checks);
        $finish;
    end
endmodule
