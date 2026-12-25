[English](README.md) | [简体中文](README.zh-CN.md)

# RISC-V Core

Independent RISC-V microarchitecture implementations targeting PYNQ-Z2 (XC7Z020), sharing the register file, ALU, immediate generator and their encoding packages in [common/rtl](common/rtl/).

## Architecture roadmap

| Architecture | Status |
|---|---|
| [RV32IM single-cycle](rv32im-single-cycle/README.md) | Active, Instruction Memory (IMEM), Program Counter (PC), Instruction Fetch Integration, Register File (RF), Immediate Generator (ImmGen), Arithmetic Logic Unit (ALU), Instruction Decoder & Control Unit, Branch Unit, Next-PC Logic, Data Memory (DMEM) and Load/Store Unit (LSU) verified and synthesized; RV32I core integrated, functionally verified and system synthesis complete; standalone MDU and RV32IM core integration functionally verified and synthesized; PYNQ-Z2 FPGA implementation, bitstream generation and physical board validation complete |
| [RV32IM multi-cycle](rv32im-multi-cycle/README.md) | Step 12 RV32IM retirement checks passed in both simulators across 224 programs, including 114,783 random commits. [50 and 100 MHz post-route checks](rv32im-multi-cycle/docs/experiments/rv32im_multicycle_system/step14_baseline/verification.md) show setup violations at both targets. [A–C baseline and plan](rv32im-multi-cycle/docs/experiments/rv32im_multicycle_system/timing_abc/verification.md). After the [D1](rv32im-multi-cycle/docs/experiments/rv32im_multicycle_system/dmem_window_check/verification.md) and [D3](rv32im-multi-cycle/docs/experiments/rv32im_multicycle_system/fault_capture/verification.md) changes, the System meets full timing at 50 MHz in an out-of-context route. 100 MHz still fails. The [50 MHz PYNQ-Z2 implementation](rv32im-multi-cycle/docs/experiments/pynq_z2_multicycle_top/verification.md) meets timing and has a bitstream, but has not been tested on the board. |
| RV32IM pipeline | Planned |
| RV64IM pipeline | Planned |

## Current implementation

- [System architecture v0.1](rv32im-single-cycle/docs/architecture/RV32IM_System_Architecture_v0.1.png)
- [Single-cycle datapath v0.2](rv32im-single-cycle/docs/architecture/RV32IM_Single_Cycle_Datapath_v0.2.png)
- [Instruction Memory (IMEM) specification](rv32im-single-cycle/docs/specifications/instruction_memory.md)
- [Instruction Memory (IMEM) verification record](rv32im-single-cycle/docs/experiments/instruction_memory/verification.md)
- [Program Counter (PC) specification](rv32im-single-cycle/docs/specifications/program_counter.md)
- [Program Counter (PC) verification record](rv32im-single-cycle/docs/experiments/program_counter/verification.md)
- [Instruction Fetch architecture](rv32im-single-cycle/docs/architecture/instruction_fetch.md)
- [Instruction Fetch Integration specification](rv32im-single-cycle/docs/specifications/instruction_fetch.md)
- [Instruction Fetch Integration verification record](rv32im-single-cycle/docs/experiments/instruction_fetch/verification.md)
- [Register File (RF) specification](rv32im-single-cycle/docs/specifications/register_file.md)
- [Register File (RF) verification record](rv32im-single-cycle/docs/experiments/register_file/verification.md)
- [Immediate Generator (ImmGen) specification](rv32im-single-cycle/docs/specifications/immediate_generator.md)
- [Immediate Generator (ImmGen) verification record](rv32im-single-cycle/docs/experiments/immediate_generator/verification.md)
- [Arithmetic Logic Unit (ALU) specification](rv32im-single-cycle/docs/specifications/alu.md)
- [Arithmetic Logic Unit (ALU) verification record](rv32im-single-cycle/docs/experiments/alu/verification.md)
- [Instruction Decoder & Control Unit specification](rv32im-single-cycle/docs/specifications/instruction_decoder.md)
- [Instruction Decoder control signal table](rv32im-single-cycle/docs/specifications/instruction_decoder_control_table.md)
- [Instruction Decoder verification record](rv32im-single-cycle/docs/experiments/instruction_decoder/verification.md)
- [Branch Unit specification](rv32im-single-cycle/docs/specifications/branch_unit.md)
- [Branch Unit verification record](rv32im-single-cycle/docs/experiments/branch_unit/verification.md)
- [Next-PC Logic specification](rv32im-single-cycle/docs/specifications/next_pc_logic.md)
- [Next-PC Logic verification record](rv32im-single-cycle/docs/experiments/next_pc_logic/verification.md)
- [Data Memory (DMEM) specification](rv32im-single-cycle/docs/specifications/data_memory.md)
- [Data Memory (DMEM) verification record](rv32im-single-cycle/docs/experiments/data_memory/verification.md)
- [Load/Store Unit (LSU) specification](rv32im-single-cycle/docs/specifications/load_store_unit.md)
- [Load/Store Unit (LSU) verification record](rv32im-single-cycle/docs/experiments/load_store_unit/verification.md)
- [Implemented RV32I Core architecture](rv32im-single-cycle/docs/architecture/rv32i_core_integration.md)
- [RV32I Core integration specification](rv32im-single-cycle/docs/specifications/rv32i_core.md)
- [RV32I Core integration verification record](rv32im-single-cycle/docs/experiments/rv32i_core/verification.md)
- [Multiply/Divide Unit (MDU) specification](rv32im-single-cycle/docs/specifications/mdu.md)
- [Multiply/Divide Unit (MDU) verification record](rv32im-single-cycle/docs/experiments/mdu/verification.md)
- [Implemented RV32IM Core architecture](rv32im-single-cycle/docs/architecture/rv32im_core_integration.md)
- [RV32IM Core integration specification](rv32im-single-cycle/docs/specifications/rv32im_core.md)
- [RV32IM Core integration verification record](rv32im-single-cycle/docs/experiments/rv32im_core/verification.md)
- [Implemented PYNQ-Z2 FPGA architecture](rv32im-single-cycle/docs/architecture/pynq_z2_implementation.md)
- [PYNQ-Z2 top specification](rv32im-single-cycle/docs/specifications/pynq_z2_top.md)
- [Final RV32IM control signal table](rv32im-single-cycle/docs/specifications/rv32im_instruction_decoder_control_table.md)
- [System verification and FPGA implementation record](rv32im-single-cycle/docs/experiments/pynq_z2/verification.md)
- [PYNQ-Z2 board programming guide](rv32im-single-cycle/docs/experiments/pynq_z2/board_programming.md)
- [Lab 01 physical board validation record](rv32im-single-cycle/docs/experiments/pynq_z2/board_validation.md)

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
