[English](README.md) | [简体中文](README.zh-CN.md)

# RISC-V Core

Independent RISC-V microarchitecture implementations targeting PYNQ-Z2 (XC7Z020), with shared RTL gradually reused from `common/rtl/`.

## Architecture roadmap

| Architecture | Status |
|---|---|
| [RV32IM single-cycle](rv32im-single-cycle/README.md) | Active, Instruction Memory (IMEM), Program Counter (PC) and Instruction Fetch Integration verified and synthesized |
| RV32IM multi-cycle | Planned |
| RV32IM pipeline | Planned |
| RV64IM pipeline | Planned |

## Current implementation

- [System architecture v0.1](rv32im-single-cycle/docs/architecture/RV32IM_System_Architecture_v0.1.png)
- [Single-cycle datapath v0.1](rv32im-single-cycle/docs/architecture/RV32IM_Single_Cycle_Datapath_v0.1.png)
- [Instruction Memory (IMEM) specification](rv32im-single-cycle/docs/specifications/instruction_memory.md)
- [Instruction Memory (IMEM) verification record](rv32im-single-cycle/docs/experiments/instruction_memory/verification.md)
- [Program Counter (PC) specification](rv32im-single-cycle/docs/specifications/program_counter.md)
- [Program Counter (PC) verification record](rv32im-single-cycle/docs/experiments/program_counter/verification.md)
- [Instruction Fetch architecture](rv32im-single-cycle/docs/architecture/instruction_fetch.md)
- [Instruction Fetch Integration specification](rv32im-single-cycle/docs/specifications/instruction_fetch.md)
- [Instruction Fetch Integration verification record](rv32im-single-cycle/docs/experiments/instruction_fetch/verification.md)

Instruction Memory (IMEM) passed 40 behavioral checks in each simulator and three Icarus parameter rejection checks. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 22 logic LUTs, 0 FFs and 0 BRAMs for the IMEM test image. Full-core timing remains to be verified.

Program Counter (PC) passed 33 behavioral checks in each simulator across two reset-vector configurations. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 32 FDRE flip-flops, 0 LUTs and 0 BRAMs for the default reset vector.

Instruction Fetch Integration passed 314 behavioral checks in each simulator, including a complete 256-word instruction-memory scan and access-fault recovery. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 19 logic LUTs, 31 FFs, 8 CARRY4 primitives and 0 BRAMs for the default configuration and test image.

[Original Instruction Memory handoff](docs/handoffs/instruction_memory_handoff.md)
