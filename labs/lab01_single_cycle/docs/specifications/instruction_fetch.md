# Instruction Fetch Integration（取指集成）

## Scope

Implement the sequential fetch portion of RV32IM Single-Cycle Architecture v0.1. The core-side instruction_fetch reuses program_counter, computes PC+4, exposes the existing instruction-memory interface, and gates PC updates. The integration top connects it to a separate instruction_memory instance.

## Core-side interface

Module: `rtl/cores/rv32/single_cycle/core/instruction_fetch.sv`.

| Name | Direction / type | Meaning |
|---|---|---|
| RESET_VECTOR | Parameter, logic [31:0] | Reset PC, default 0x00000000 |
| clk | Input | Rising-edge clock |
| rst | Input | Active-high synchronous reset |
| fetch_en | Input | Allow a sequential fetch and PC update |
| imem_addr | Output [31:0] | Current PC, byte address |
| imem_rdata | Input [31:0] | Combinational instruction data from IMEM |
| imem_access_fault | Input | Current IMEM access fault |
| instr | Output [31:0] | Instruction data from IMEM |
| fetch_valid | Output | Current instruction eligible for fetch advancement |
| halted | Output | Latched fetch halt caused by an access fault |

## Integration-top interface

Module: `rtl/cores/rv32/single_cycle/top/instruction_fetch_top.sv`. The top contains separate instruction_fetch and instruction_memory instances. PC and IMEM retain their existing interfaces and semantics.

| Name | Direction / type | Meaning |
|---|---|---|
| RESET_VECTOR | Parameter, logic [31:0] | Reset PC, default 0x00000000 |
| DEPTH_WORDS | Parameter, integer | IMEM capacity in words, default 256 |
| BASE_ADDR | Parameter, logic [31:0] | IMEM base byte address, default 0x00000000 |
| INIT_FILE | Parameter, string | Optional IMEM initialization image, default empty |
| clk | Input | Rising-edge clock |
| rst | Input | Active-high synchronous reset |
| fetch_en | Input | Allow sequential fetch |
| pc | Output [31:0] | Current PC, wired to the IMEM byte-address input |
| instr | Output [31:0] | IMEM word for the current PC |
| fetch_valid | Output | Qualified current instruction |
| imem_access_fault | Output | Current IMEM alignment/range fault |
| halted | Output | Latched fetch halt |

## Datapath and control

```text
pc_plus4 = pc + 32'd4
imem_addr = pc
instr = imem_rdata
fetch_valid = fetch_en && !rst && !halted && !imem_access_fault
pc_en = fetch_valid
```

The 32-bit addition wraps modulo 2^32. IMEM checks the resulting current address, including its alignment and full configured range. A valid instruction at the last legal address may advance the PC to the first invalid address; that address is preserved for diagnosis.

| Condition just before rising edge | PC after edge | halted after edge |
|---|---|---|
| rst = 1 | RESET_VECTOR | 0 |
| rst = 0, imem_access_fault = 1 | Previous PC | 1 |
| rst = 0, fault = 0, halted = 1 | Previous PC | 1 |
| rst = 0, fault = 0, halted = 0, fetch_en = 1 | Previous PC + 4 | 0 |
| rst = 0, fault = 0, halted = 0, fetch_en = 0 | Previous PC | 0 |

Reset has priority over fault latching and PC enable. While rst is asserted, fetch_valid is zero; the PC and halted registers respond at the rising edge. An invalid reset address produces an IMEM fault and causes a halt on the first rising edge after reset is released.

The current access fault suppresses fetch_valid and pc_en combinationally, independently of fetch_en. The halted state is latched on the next rising edge and persists until synchronous reset, even when an external memory's fault signal later clears. There is no combinational loop because IMEM's address is the registered PC and its range check is independent of fetch enable.

The instr output follows the raw combinational IMEM word, including when fetch is disabled. Consumers use fetch_valid to qualify it. A zero word or an EBREAK encoding at a legal address is fetched like any other word, as instruction decoding is outside this work. Before the first rising edge with rst asserted, PC and halt state are unspecified.

## Verification and synthesis

Run from the repository root:

```bash
bash scripts/simulation/single_cycle/run_fetch_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_fetch_xsim.sh
bash scripts/synthesis/single_cycle/run_fetch_synth.sh
```

The self-checking integration test covers the full 256-word default ROM, a relocated non-power-of-two ROM, a ROM ending at the 32-bit address-space boundary, a misaligned reset vector, and the core-side external interface with a transient fault. It checks sequential reads, pause/resume, reset priority and synchrony, invalid-address data, immediate fault gating, sticky halt, and reset recovery.

Vivado out-of-context synthesis targets instruction_fetch_top on xc7z020clg400-1 with the default 256-word populated test image. The architecture does not specify standalone clock or I/O constraints, so the report includes unconstrained timing paths.

See the [architecture mapping](../architecture/instruction_fetch.md) and [verification record](../experiments/instruction_fetch/verification.md).
