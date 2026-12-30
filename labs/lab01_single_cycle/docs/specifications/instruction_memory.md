# Instruction Memory（指令存储器，IMEM）

Status: RTL reviewed against architecture v0.1; Icarus Verilog and Vivado XSim behavioral simulation passed. Vivado 2024.1.1 out-of-context synthesis on XC7Z020 passed.

## Scope

Lab 01 — RV32IM Single-Cycle CPU. Implement an independent, Harvard-style, read-only instruction memory. Treat each stored instruction as an opaque 32-bit word. The M extension does not change IMEM encoding width or its port interface. No PC, decoder, bus, startup code, or data-memory module is required for this module.

## Parameters / interface

| Name | Default / Type | Meaning |
|---|---|---|
| DEPTH_WORDS | 256 | Number of 32-bit words; supports non-power-of-two depth |
| BASE_ADDR | 0x00000000 | Four-byte-aligned base byte address |
| INIT_FILE | empty string | Optional word-oriented hex file for ROM initialization |
| imem_addr | input [31:0] | CPU byte address |
| imem_rdata | output [31:0] | Combinational instruction read result |
| imem_access_fault | output | 1 when address is misaligned or outside configured range |

No clock, reset, or write interface. Configuration must have DEPTH_WORDS > 0, aligned BASE_ADDR and no 32-bit address-space wraparound.

## Address mapping

Byte offset = address − base; word offset = byte offset >> 2.
For the default parameters, word index is address[9:2]; the legal byte-addressed range is
0x00000000 through 0x000003FF, and aligned instruction addresses are 0x00000000 through 0x000003FC.

The address is valid only if:
- the low two address bits are zero;
- the unsigned address is greater than or equal to BASE_ADDR; and
- the full word offset (not merely the truncated ROM index) is below DEPTH_WORDS.

Example: 0x00000400 would produce a truncated word index of zero, but is rejected.

At an invalid address, imem_access_fault = 1 and imem_rdata = 0. At a legal address, the fault output is zero even if the stored instruction is zero. Core-level instruction legality and instruction-address-misaligned reason priority remain the CPU's responsibility.

## Initialization and timing

Unused words default to 0x00000000 (an illegal instruction for the intended RV32IM core, not an address fault). A hex file may overwrite them with one 32-bit instruction word per line. Example:

| Address | Hex instruction | Assembly |
|---|---|---|
| 0x0 | 00500093 | addi x1,x0,5 |
| 0x4 | 00300113 | addi x2,x0,3 |
| 0x8 | 002081B3 | add x3,x1,x2 |
| 0xC | 02208233 | mul x4,x1,x2 |
| 0x10 | 00100073 | ebreak |

Standard readmemh word-address directives (for example, `@00000004`) may skip words in a sparse image; skipped words retain the zero initialization. Configuration checks reject zero or negative depth, misaligned base and a range extending past the 32-bit address space at simulation time zero.

The ROM is read combinationally. Changing the address updates instruction/fault after combinational propagation; the testbench needs no clock. `$readmemh` loads hexadecimal *words*, not byte-swapped strings. For Vivado, add the initialization file as a memory source and verify availability during both simulation and synthesis.

PYNQ-Z2 implementation: asynchronous read is intentional for the current single-cycle datapath. Do not assume dedicated synchronous-read BRAM inference; check the post-synthesis memory resource report and timing. A future BRAM-backed implementation would require revised fetch timing/interface.

## Verification

Run from the repository root:

```bash
bash scripts/simulation/single_cycle/run_imem_tb.sh
# With Vivado tools available:
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_imem_xsim.sh
bash scripts/synthesis/single_cycle/run_imem_synth.sh
```

The self-checking testbench retains the original 26 checks and adds 14 checks across four instances:

| Check IDs | Depth | Base | Coverage |
|---|---:|---|---|
| 01–15 | 256 | 0x00000000 | RV32I/M word reads, zero word, last legal word, misalignment, range/alias rejection, recovery |
| 16–22 | 3 | 0x00001000 | Relocation, underflow, non-power-of-two boundary, misalignment and alias rejection |
| 23–26 | 1 | 0xFFFFFFFC | Empty initialization, exact address-space end, misalignment and wrap rejection |
| 27–40 | 5 | 0x80000004 | Unsigned high base, sparse image, zero fill, bounds, alias rejection, misalignment and recovery |

Both behavioral simulators completed 40 of 40 checks. Icarus also rejected three illegal static configurations at time zero. The waveform was checked against all 40 sampled address/data/fault values. The testbench uses 1 ns of combinational settling per check and finishes at 40 ns.

See [verification record](../experiments/instruction_memory/verification.md) for actual commands, logs, waveform paths and synthesis limitations.

## Acceptance criteria

1. All original 26 and added 14 behavioral self-checks pass. **Passed.**
2. Waveforms confirm combinational read and correct address mapping. **Passed for the four tested configurations.**
3. Misaligned and out-of-range directed addresses return zero with the fault asserted, including cases where the truncated index aliases an initialized word. **Passed.**
4. Vivado out-of-context synthesis verifies actual ROM mapping and resource use before core integration. **Passed.** The populated 256-word test image maps to 22 logic LUTs, 0 FFs and 0 BRAMs on xc7z020clg400-1. Full-core timing remains to be verified.

The instruction memory is complete. Data memory development requires user review before proceeding.
