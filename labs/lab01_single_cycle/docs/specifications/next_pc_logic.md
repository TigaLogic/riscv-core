# Next-PC Logic（下一 PC 控制）

## Scope

The combinational next_pc_logic implements the target calculation and next-PC multiplexer of RV32IM Single-Cycle Architecture v0.1. It accepts the existing sequential PC+4 value, the ImmGen immediate, the ALU result and the Decoder's control selection. Target addresses are 32-bit byte addresses.

## Interface

Module: `rtl/cores/rv32/single_cycle/core/next_pc_logic.sv`.

| Name | Direction / type | Meaning |
|---|---|---|
| pc | Input [31:0] | Current registered PC |
| pc_plus4 | Input [31:0] | Shared sequential address, computed once by fetch datapath |
| imm | Input [31:0] | Sign-extended immediate from immediate_generator |
| alu_result | Input [31:0] | ALU result, rs1_data + imm for JALR |
| next_pc_sel | Input [1:0] | Decoder selection from decode_ctrl_pkg |
| branch_taken | Input | Qualified comparison result from branch_unit |
| next_pc | Output [31:0] | Selected candidate for the next PC |
| target_misaligned | Output | Taken control transfer target violates four-byte alignment |

## Target calculation and control

```text
pc_target = pc + imm
jalr_target = {alu_result[31:1], 1'b0}
```

The target addition wraps modulo 2^32. ImmGen already assembles and sign-extends B/J offsets, including the implicit zero low bit. JALR uses the existing ALU's ADD operation and clears bit 0 of the completed sum, including when the addition wraps.

| next_pc_sel | Code | Condition | next_pc | target_misaligned |
|---|---:|---|---|---|
| NEXT_PC_SEQ | 0 | Any | pc_plus4 | 0 |
| NEXT_PC_BRANCH | 1 | branch_taken=0 | pc_plus4 | 0 |
| NEXT_PC_BRANCH | 1 | branch_taken=1 | pc_target | OR of pc_target[1:0] |
| NEXT_PC_JAL | 2 | Any | pc_target | OR of pc_target[1:0] |
| NEXT_PC_JALR | 3 | Any | jalr_target | OR of jalr_target[1:0] |

All selection encodings match the existing decode_ctrl_pkg. Default selection is pc_plus4 with no target fault. In four-state simulation, unknown next_pc_sel or an unknown branch_taken in branch mode selects this default.

RV32I in the current architecture uses IALIGN=32. A taken branch and either unconditional jump must have target bits [1:0] equal to zero. The JALR alignment check follows bit-0 clearing: ALU sums ending in 00 or 01 give an aligned target, and sums ending in 10 or 11 give a misaligned target. A non-taken branch never examines its unused target for a fault. Current-PC alignment and IMEM range checking remain the responsibility of the fetch/IMEM fault logic.

The output next_pc retains the actual selected candidate, including a misaligned target. The external v0.1 fault guard uses target_misaligned to suppress pc_en, register writes (including JAL/JALR link writes), memory requests and commit. It also latches the architectural halt reason on the clock edge. This module contains no clock, reset or PC register.

## Connection to Instruction Fetch

The existing instruction_fetch is the verified sequential fetch subset. Its internal pc_plus4 is driven by imem_addr + 4 and directly connected to program_counter.next_pc. The integration top currently exposes only the sequential fetch interface.

For full-core integration, route this existing PC+4 computation to next_pc_logic.pc_plus4 and the write-back mux, route the registered PC to next_pc_logic.pc, and connect the selected next_pc to program_counter.next_pc. Reuse the independent PC register and its existing enable. Full-core fault and stop logic then drives pc_en. The current sequential fetch wrapper retains its interface and original behavior for its standalone verification.

```mermaid
flowchart LR
    PC[program_counter] -->|pc| ADD[Existing PC + 4]
    PC -->|pc| NPC[next_pc_logic]
    ADD -->|pc_plus4| NPC
    ADD -->|pc_plus4| WB[Write-back mux]
    PC --> IMEM[Independent IMEM]
    IMEM -->|instr| DEC[instruction_decoder]
    IMEM -->|instr| IMM[immediate_generator]
    DEC -->|imm_sel| IMM
    DEC -->|branch_en / funct3| BR[branch_unit]
    RF[Register File] --> BR
    BR -->|branch_taken| NPC
    DEC -->|next_pc_sel| NPC
    IMM -->|imm| NPC
    IMM --> ALU[Existing ALU]
    RF --> ALU
    ALU -->|alu_result| NPC
    NPC -->|next_pc| PC
    NPC -->|target_misaligned| GUARD[Fault / execution guard]
    IMEM -->|imem_access_fault| GUARD
    GUARD -->|pc_en| PC
```

The diagram describes the intended connection at full-core integration. The new module can be verified independently and in the combinational decode/execute testbench with actual Decoder, ImmGen, ALU and Branch Unit instances. The current task does not extend the sequential fetch interface.

## Verification

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_next_pc_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_next_pc_xsim.sh
bash scripts/synthesis/single_cycle/run_next_pc_synth.sh
```

The testbench checks sequential address selection, taken and untaken branches, JAL and JALR, forward and reverse offsets, modular wrap, alignment after JALR bit clearing, and legal and illegal decoded instruction paths. Independent synthesis targets xc7z020clg400-1.

See the [actual verification record](../experiments/next_pc_logic/verification.md) and [branch unit specification](branch_unit.md).
