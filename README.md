[English](README.md) | [简体中文](README.zh-CN.md)

# RISC-V Core

Independent RISC-V microarchitecture implementations targeting PYNQ-Z2 (XC7Z020), with shared RTL gradually reused from `common/rtl/`.

## Architecture roadmap

| Architecture | Status |
|---|---|
| [RV32IM single-cycle](rv32im-single-cycle/README.md) | Active, Instruction Memory (IMEM) verified and synthesized |
| RV32IM multi-cycle | Planned |
| RV32IM pipeline | Planned |
| RV64IM pipeline | Planned |

## Current implementation

- [System architecture v0.1](rv32im-single-cycle/docs/architecture/RV32IM_System_Architecture_v0.1.png)
- [Single-cycle datapath v0.1](rv32im-single-cycle/docs/architecture/RV32IM_Single_Cycle_Datapath_v0.1.png)
- [Instruction Memory (IMEM) specification](rv32im-single-cycle/docs/specifications/instruction_memory.md)
- [Instruction Memory (IMEM) verification record](rv32im-single-cycle/docs/experiments/instruction_memory/verification.md)

Instruction Memory (IMEM) passed 40 behavioral checks in each simulator and three Icarus parameter rejection checks. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 22 logic LUTs, 0 FFs and 0 BRAMs for the IMEM test image. Full-core timing remains to be verified.

[Repository development guidelines](AGENTS.md)

[Original Instruction Memory handoff](docs/handoffs/instruction_memory_handoff.md)
