[English](README.md) | [简体中文](README.zh-CN.md)

# Phase 2 · RISC-V Core Development

The project evolves RV32IM into configurable, reusable embedded RV32 processor IP. Each core owns its sequencing and shares [interface-defined RTL](rtl/common/). The labs document the tested RV32I and M instructions, fault handling and memory limits.

## Phase 2 roadmap and status

Labs are ordered learning and validation milestones. One CPU version can span multiple labs. The first three cores retain their original datapaths and cycle behavior. Production Core evolves independently as long-lived IP beyond the Lab 11 integration milestone. Phase 3 and Magic Tower (魔塔) SoC integration start after Lab 08, alongside Labs 09–11 in sequence.

| Lab | Goal | Status |
|---|---|---|
| 01 | [Single cycle](labs/lab01_single_cycle/README.md) | Combinational MDU, asynchronous reads. Prior 6.25 MHz board test |
| 02 | [Multi-cycle](labs/lab02_multi_cycle/README.md) | FSM, synchronous BRAM. Prior 50 MHz board test. Missed 100 MHz |
| 03 | [Five-stage pipeline](labs/lab03_five_stage_pipeline/README.md) | IF/ID/EX/MEM/WB, blocking MDU. 03.21 board self-test and BTN0 restart passed at 50 MHz. 03.22 CoreMark RTL runs passed |
| 04 | CSRs, traps and interrupts | Planned |
| 05 | PMP and privilege | Planned |
| 06 | ISA extensions | Planned |
| 07 | Introduce cache | Planned |
| 08 | Introduce AXI interface | Planned |
| 09 | Branch prediction | Planned |
| 10 | Non-blocking execution | Planned |
| 11 | Debug, RTOS and core integration | Planned |

## Layout and verification

[Repository architecture](docs/architecture/repository_architecture.md) describes shared IP, cores and lab records. Separate SystemVerilog lists under configs compile packages before modules and systems. Reusable units live in rtl/common and individual cores in rtl/cores/rv32. Testbenches, assertions and models live in verification/cores. Programs, images and generators live in software/tests. The labs directory holds bilingual manuals, specifications, diagrams and experiments.

| Core | Compile order | Tops and clocks | Existing coverage |
|---|---|---|---|
| single_cycle | [19 sources](configs/single_cycle/rtl.f) | [Config](configs/single_cycle/core.sh) | 40 RV32I mnemonics and 8 M instructions |
| multi_cycle | [23 sources](configs/multi_cycle/rtl.f) | [Config](configs/multi_cycle/core.sh) | 38 RV32I and 8 M instructions retire. ECALL/EBREAK halt |
| pipeline5 | [36 sources](configs/pipeline5/rtl.f) | [Config](configs/pipeline5/core.sh) | Synchronous memory. The core defaults to ENABLE_M=0. RV32IM tests and board enable M |

Run from the repository root with Bash, GNU Make, Python 3.9+, Icarus 11 and GNU RISC-V Binutils. XSim, synthesis and implementation require Vivado 2024.1 series. Waveform plots require matplotlib. Both test and sim run a system smoke test. The first two cores default to Icarus and accept SIM=xsim. The pipeline compares both simulators. Its full regression includes unit synthesis, hazards, random tests, waveforms and board simulation. Without CORE, regression runs all three in order. For Labs 02 and 03, SUITE adds 46 external programs. Outputs go under build.

`make coremark` runs both CoreMark seed sets on all three RTL cores, including pipeline DIV_STEPS=1/2/4. It requires Verilator 5, host GCC/G++ and a RISC-V GCC toolchain. The first run fetches pinned EEMBC sources unless COREMARK_DIR is set. Use `make coremark MODE=debug` for a short unscored test. With modeled clocks of 6.25/50/50 MHz, the performance runs achieved 20.18/29.31/83.87 iterations per second. These are RTL simulation results. [Setup, scope and logs](reports/coremark/README.md) (Chinese)

```bash
make help
make test CORE=single_cycle
source /path/to/Vivado/2024.1/settings64.sh
make sim CORE=multi_cycle SIM=xsim
make test CORE=pipeline5
make regression CORE=multi_cycle SUITE=/path/to/riscv-tests
make regression
make synth CORE=single_cycle
make impl CORE=pipeline5
```

## FPGA and PYNQ-Z2 validation

The [board project](fpga/pynq_z2/) targets xc7z020clg400-1 with a 125 MHz input. The synth target runs standalone synthesis and also routes the pipeline at 20 ns. The impl target uses the selected XDC, Clocking Wizard and self-test ROM, checks timing and DRC, and writes a bitstream under build/pynq_z2 without programming hardware. Check implementation_result.txt and the bitstream digest. For multi-cycle and pipeline builds also check routed netlist simulation. Confirm the board, image and clock before separate JTAG testing of the LED signature and BTN0 restart.

The [Lab 01](labs/lab01_single_cycle/docs/experiments/pynq_z2/board_validation.md) and [Lab 02](labs/lab02_multi_cycle/docs/experiments/pynq_z2_multicycle_top/verification.md) board tests are historical. The [Lab 03 implementation](labs/lab03_five_stage_pipeline/docs/experiments/pynq_z2_pipeline_top/verification.md) met 50 MHz. The [03.21 hardware record](labs/lab03_five_stage_pipeline/docs/experiments/pynq_z2_pipeline_top/hardware_2026-12-29/verification.md) documents JTAG configuration and the user-confirmed self-test and BTN0 restart. Standalone systems missed 100 MHz. Icarus 11 hits an internal assertion elaborating the multi-cycle and pipeline system tops alone. Use the existing testbench tops or XSim. See the [regression comparison](reports/restructuring/regression_comparison.md), [migration map](docs/maintenance/migration_map.md) and [earlier two-core results](docs/verification/repository_refactoring.md).

The SUITE command above reproduces all 224 Lab 02 programs. The earlier two-core migration recorded 127,504 Lab 02 retirements with identical traces and board setup margins of +14.480 ns for Lab 01 and +0.876 ns for Lab 02. All three cores have separate instruction and data memories. CSRs, interrupts, privilege, compressed instructions and caches remain unimplemented.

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
