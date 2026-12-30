[English](README.md) | [简体中文](README.zh-CN.md)

# Phase 2 · RISC-V Core Development

The project evolves RV32IM into configurable, reusable embedded RV32 processor IP. Each core owns its sequencing and shares [interface-defined RTL](rtl/common/). The labs document the tested RV32I and M instructions, fault handling and memory limits.

## Six milestones and Lab roadmap

| Milestone | Labs and goals | Core status |
|---|---|---|
| [single_cycle](labs/lab01_single_cycle/README.md) | 01 Single-cycle | IMPLEMENTED · SIMULATED · SYNTHESIZED · TIMING VERIFIED · HARDWARE VERIFIED (6.25 MHz) |
| [multi_cycle](labs/lab02_multi_cycle/README.md) | 02 Multi-cycle | IMPLEMENTED · SIMULATED · SYNTHESIZED · TIMING VERIFIED · HARDWARE VERIFIED (50 MHz). 100 MHz missed timing |
| [pipeline5](labs/lab03_pipeline5/README.md) | 03 Five-stage blocking pipeline | DESIGNED, formal integration pending |
| embedded | 04 CSR, traps and interrupts → 05 privilege and PMP → 06 ISA extensions and fetch → 07 cache and memory subsystem → 08 bus and memory ordering | PLANNED |
| high_performance | 09 Branch prediction → 10 non-blocking execution | PLANNED |
| production | 11 Debug, RTOS and qualification | PLANNED, internal engineering milestone |

## Layout and builds

[Repository architecture](docs/development/repository_architecture.md) covers dependencies and configuration. See `rtl/cores/rv32/` for cores, `verification/cores/` for tests, `software/tests/` for programs and `fpga/pynq_z2/` for the board. Run from the repository root with CORE set to single_cycle or multi_cycle. Use Bash, GNU Make, Python 3.9+, Icarus 11, GNU RISC-V Binutils and Vivado 2024.1 series.

```bash
make sim CORE=single_cycle
make regression CORE=multi_cycle
source /path/to/Vivado/2024.1/settings64.sh
make sim CORE=multi_cycle SIM=xsim
make synth CORE=single_cycle
make impl CORE=multi_cycle
```

PYNQ-Z2 uses xc7z020clg400-1. Simulation defaults to Icarus. Synthesis analyzes standalone designs. Implementation builds a bitstream. Each invocation gets a unique directory under `build/`. The [migration report](docs/verification/repository_refactoring.md) separates reruns from historical board tests. Lab 02 runs 178 of the historical 224 programs by default. The other 46 require `SUITE=/path/to/riscv-tests`. CoreMark has no score and BENCHMARK VERIFIED is pending. Future cores and CoreMark return nonzero.

Reproduce all 224 cases with the command below. See the [Lab 01 board record](labs/lab01_single_cycle/docs/experiments/pynq_z2/board_validation.md), [Lab 02 board record](labs/lab02_multi_cycle/docs/experiments/pynq_z2_multicycle_top/verification.md), [single-cycle manual](labs/lab01_single_cycle/README.md) and [multi-cycle manual](labs/lab02_multi_cycle/README.md) for hardware evidence, ISA limits, interfaces and tool details.

```bash
make regression CORE=multi_cycle SUITE=/path/to/riscv-tests
```

Both cores passed Icarus regression, XSim system smoke tests, synthesis and board implementation after migration. Lab 02 retired 127,504 instructions in 224 programs with identical pre- and post-migration traces. Routed setup slack was +14.480 ns and +0.876 ns respectively. HARDWARE VERIFIED refers to historical board self-tests.

## Sources and configuration

| Entry point | Single-cycle | Multi-cycle |
|---|---|---|
| Compile order | [19 sources](configs/single_cycle/rtl.f) | [23 sources](configs/multi_cycle/rtl.f) |
| Tops, regression and clocks | [single_cycle](configs/single_cycle/core.sh) | [multi_cycle](configs/multi_cycle/core.sh) |
| ISA coverage | 40 RV32I mnemonics and 8 M instructions | 38 RV32I and 8 M instructions retire normally. ECALL and EBREAK halt the core |

Both cores use separate instruction and data memories. CSRs, interrupts, privilege, compressed instructions and caches belong to later labs. Source lists use repository-relative paths. [PYNQ-Z2](fpga/pynq_z2/) holds clocking, reset and pin constraints. Runs go under `build/<core>/` and board implementations under `build/pynq_z2/<core>/`.

## Lab 01 implementation and historical evidence

- [System architecture v0.1](labs/lab01_single_cycle/docs/architecture/RV32IM_System_Architecture_v0.1.png)
- [Single-cycle datapath v0.2](labs/lab01_single_cycle/docs/architecture/RV32IM_Single_Cycle_Datapath_v0.2.png)
- [Instruction Memory (IMEM) specification](labs/lab01_single_cycle/docs/specifications/instruction_memory.md)
- [Instruction Memory (IMEM) verification record](labs/lab01_single_cycle/docs/experiments/instruction_memory/verification.md)
- [Program Counter (PC) specification](labs/lab01_single_cycle/docs/specifications/program_counter.md)
- [Program Counter (PC) verification record](labs/lab01_single_cycle/docs/experiments/program_counter/verification.md)
- [Instruction Fetch architecture](labs/lab01_single_cycle/docs/architecture/instruction_fetch.md)
- [Instruction Fetch Integration specification](labs/lab01_single_cycle/docs/specifications/instruction_fetch.md)
- [Instruction Fetch Integration verification record](labs/lab01_single_cycle/docs/experiments/instruction_fetch/verification.md)
- [Register File (RF) specification](labs/lab01_single_cycle/docs/specifications/register_file.md)
- [Register File (RF) verification record](labs/lab01_single_cycle/docs/experiments/register_file/verification.md)
- [Immediate Generator (ImmGen) specification](labs/lab01_single_cycle/docs/specifications/immediate_generator.md)
- [Immediate Generator (ImmGen) verification record](labs/lab01_single_cycle/docs/experiments/immediate_generator/verification.md)
- [Arithmetic Logic Unit (ALU) specification](labs/lab01_single_cycle/docs/specifications/alu.md)
- [Arithmetic Logic Unit (ALU) verification record](labs/lab01_single_cycle/docs/experiments/alu/verification.md)
- [Instruction Decoder & Control Unit specification](labs/lab01_single_cycle/docs/specifications/instruction_decoder.md)
- [Instruction Decoder control signal table](labs/lab01_single_cycle/docs/specifications/instruction_decoder_control_table.md)
- [Instruction Decoder verification record](labs/lab01_single_cycle/docs/experiments/instruction_decoder/verification.md)
- [Branch Unit specification](labs/lab01_single_cycle/docs/specifications/branch_unit.md)
- [Branch Unit verification record](labs/lab01_single_cycle/docs/experiments/branch_unit/verification.md)
- [Next-PC Logic specification](labs/lab01_single_cycle/docs/specifications/next_pc_logic.md)
- [Next-PC Logic verification record](labs/lab01_single_cycle/docs/experiments/next_pc_logic/verification.md)
- [Data Memory (DMEM) specification](labs/lab01_single_cycle/docs/specifications/data_memory.md)
- [Data Memory (DMEM) verification record](labs/lab01_single_cycle/docs/experiments/data_memory/verification.md)
- [Load/Store Unit (LSU) specification](labs/lab01_single_cycle/docs/specifications/load_store_unit.md)
- [Load/Store Unit (LSU) verification record](labs/lab01_single_cycle/docs/experiments/load_store_unit/verification.md)
- [Implemented RV32I Core architecture](labs/lab01_single_cycle/docs/architecture/rv32i_core_integration.md)
- [RV32I Core integration specification](labs/lab01_single_cycle/docs/specifications/rv32i_core.md)
- [RV32I Core integration verification record](labs/lab01_single_cycle/docs/experiments/rv32i_core/verification.md)
- [Multiply/Divide Unit (MDU) specification](labs/lab01_single_cycle/docs/specifications/mdu.md)
- [Multiply/Divide Unit (MDU) verification record](labs/lab01_single_cycle/docs/experiments/mdu/verification.md)
- [Implemented RV32IM Core architecture](labs/lab01_single_cycle/docs/architecture/rv32im_core_integration.md)
- [RV32IM Core integration specification](labs/lab01_single_cycle/docs/specifications/rv32im_core.md)
- [RV32IM Core integration verification record](labs/lab01_single_cycle/docs/experiments/rv32im_core/verification.md)
- [Implemented PYNQ-Z2 FPGA architecture](labs/lab01_single_cycle/docs/architecture/pynq_z2_implementation.md)
- [PYNQ-Z2 top specification](labs/lab01_single_cycle/docs/specifications/pynq_z2_top.md)
- [Final RV32IM control signal table](labs/lab01_single_cycle/docs/specifications/rv32im_instruction_decoder_control_table.md)
- [System verification and FPGA implementation record](labs/lab01_single_cycle/docs/experiments/pynq_z2/verification.md)
- [PYNQ-Z2 board programming guide](labs/lab01_single_cycle/docs/experiments/pynq_z2/board_programming.md)
- [Lab 01 physical board validation record](labs/lab01_single_cycle/docs/experiments/pynq_z2/board_validation.md)

Instruction Memory (IMEM) passed 40 behavioral checks in each simulator and three Icarus parameter rejection checks. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 22 logic LUTs, 0 FFs and 0 BRAMs for the IMEM test image. See the RV32IM Core integration results below for system timing.

Program Counter (PC) passed 33 behavioral checks in each simulator across two reset-vector configurations. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 32 FDRE flip-flops, 0 LUTs and 0 BRAMs for the default reset vector.

Instruction Fetch Integration passed 314 behavioral checks in each simulator, including a complete 256-word instruction-memory scan and access-fault recovery. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 19 logic LUTs, 31 FFs, 8 CARRY4 primitives and 0 BRAMs for the default configuration and test image.

Register File (RF) passed 1114 behavioral checks in each simulator, including all 1024 ordered read-address pairs. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 113 Slice LUTs (65 logic LUTs and 48 distributed RAM LUTs), 0 FFs and 0 BRAMs.

Immediate Generator (ImmGen) passed 205 behavioral checks in each simulator covering I/S/B/U/J formats, shared immediate select encoding and undefined select values. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 32 logic LUTs, 0 FFs and 0 BRAMs.

Arithmetic Logic Unit (ALU) passed 1534 checks in each simulator across four XLEN configurations including 1280 deterministic randomized operand pairs. Vivado 2024.1.1 out-of-context synthesis of the default 32-bit ALU passed on xc7z020clg400-1 using 420 logic LUTs, 24 CARRY4 primitives, 0 FFs, 0 DSPs and 0 BRAMs.

Instruction Decoder & Control Unit passed 2318 behavioral checks in each simulator, covering all 40 RV32I base instructions and 1473 illegal or unsupported encoding cases. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 56 logic LUTs, 0 FFs, 0 latches, 0 DSPs and 0 BRAMs.

Branch Unit passed 1040 behavioral checks in each simulator, including all six branch conditions and both decoded enable values. Next-PC Logic passed 45 checks in each simulator, including 22 checks with the actual Decoder, ImmGen, ALU and Branch Unit. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 72 logic LUTs and 18 CARRY4 primitives for Branch Unit, and 65 logic LUTs and 8 CARRY4 primitives for Next-PC Logic. Each uses 0 FFs, 0 latches, 0 DSPs and 0 BRAMs.

Data Memory (DMEM) passed 2753 behavioral checks in each simulator across four configurations. Icarus also rejected four invalid parameter configurations. Vivado 2024.1.1 out-of-context synthesis of the default 1 KiB DMEM passed on xc7z020clg400-1 using 179 Slice LUTs (51 logic LUTs and 128 distributed RAM LUTs), 0 FFs, 0 latches and 0 BRAMs.

Load/Store Unit (LSU) passed 950 checks in each simulator, including 774 direct checks and 176 checks on the integrated Decoder, ImmGen, ALU, LSU and DMEM datapath. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 96 logic LUTs, 0 FFs, 0 latches, 0 DSPs and 0 BRAMs.

The integrated RV32I system passed all 232 checks in each simulator across 20 program/stop/fault scenarios, covering all 40 RV32I base instruction mnemonics. All 22 prior-module regression runs passed. Vivado 2024.1.1 out-of-context synthesis of the populated system on xc7z020clg400-1 used 1342 Slice LUTs (1166 logic LUTs and 176 distributed RAM LUTs), 139 FFs, 0 latches, 0 DSPs and 0 BRAMs, with no combinational loops. The initial 10 ns analysis reference had WNS -9.631 ns. Resynthesis with a 20 ns (50 MHz) clock constraint met the specified post-synthesis timing constraints (WNS +0.369 ns, WHS +0.283 ns), with the same reported resource usage. Placement, routing and hardware validation remain pending.

Multiply/Divide Unit (MDU) passed 6181 checks in each simulator, covering all eight RV32M operations, boundary operands and 512 deterministic random pairs per operation. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 1468 logic LUTs, 189 CARRY4 primitives, 4 DSP48E1s, 0 FFs and 0 latches. All four multiply modes meet the original 20 ns budget; division and remainder exceed it, with a maximum synthesized path estimate of 108.088 ns. Resynthesis with a 125 ns (8 MHz) reference budget meets the specified post-synthesis delay constraints (WNS +16.912 ns, TNS 0).

RV32IM Core integration passed 2329 extended-decoder checks and 271 system checks in each simulator, covering all 48 RV32I/M instructions and 19 dynamic M commits. All 26 prior-module and RV32I regression runs passed. Vivado 2024.1.1 synthesized RV32I and RV32IM on xc7z020clg400-1 with the same 125 ns (8 MHz) constraint and instruction image. RV32IM uses 2896 Slice LUTs (including 176 distributed RAM LUTs), 140 FFs, 253 CARRY4 primitives, 4 DSP48E1s, 0 latches and 0 BRAMs. Post-synthesis WNS is +12.339 ns, critical path estimate is 112.349 ns, and zero combinational loops were reported. See the system verification and FPGA implementation results below for PYNQ-Z2 placement, routing and bitstream generation.

System verification and PYNQ-Z2 FPGA implementation completed using Vivado 2024.1.1. All 30 regression runs passed, with 19359 self-checks in each simulator. Board simulation verified the complete trace, reset, faults and PASS/FAIL signature. The first routed 10 MHz implementation had WNS -12.234 ns. Reducing the target to 6.25 MHz (160 ns) and refining reset synchronization produced final WNS +14.480 ns, WHS +0.122 ns, zero TNS/THS, zero unconstrained internal endpoints and zero DRC errors. The final design uses 2760 Slice LUTs, 97 FFs, 4 DSP48E1s, 0 BRAMs and 1 MMCM. Bitstream generation completed. On 2026-12-20, JTAG programming and configuration readback passed, and the user confirmed the PASS LEDs and BTN0 restart. Lab 01 board validation passed. The official architectural test suite remains pending.

[Original Instruction Memory handoff](docs/handoffs/instruction_memory_handoff.md)
