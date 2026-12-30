[English](README.md) | [简体中文](README.zh-CN.md)

# RV32IM Single-Cycle CPU

Run commands from the repository root. `make sim CORE=single_cycle` · `make regression CORE=single_cycle` · [RTL](../../configs/single_cycle/rtl.f) · [Migration checks](../../docs/verification/repository_refactoring.md)

Lab 03 [CoreMark RTL simulation](../../reports/coremark/README.md) (Chinese) uses `make coremark CORE=single_cycle`. The performance run achieved 20.18 iterations/s at a modeled 6.25 MHz. The benchmark memory configuration was tested in simulation only.

## Instruction Memory (IMEM)

Independent instruction ROM for the RV32IM Single-Cycle Architecture v0.1, targeting PYNQ-Z2 (XC7Z020). The default capacity is 256 × 32 bits (1 KiB). Asynchronous instruction fetch uses a 32-bit byte address, returns a 32-bit instruction and asserts an access fault for misaligned or out-of-range addresses. The ROM supports a configurable aligned base, positive depth and optional word-oriented hex initialization. Uninitialized words are zero.

- [Architecture v0.1](docs/architecture/RV32IM_System_Architecture_v0.1.png)
- [Single-cycle datapath v0.2](docs/architecture/RV32IM_Single_Cycle_Datapath_v0.2.png)
- [Editable single-cycle datapath v0.2 (SVG)](docs/architecture/RV32IM_Single_Cycle_Datapath_v0.2.svg)
- [Editable architecture diagrams](docs/architecture/RV32IM_Architecture_v0.1.drawio)
- [RTL](../../rtl/cores/rv32/single_cycle/memory/instruction_memory.sv)
- [Interface and design specification](docs/specifications/instruction_memory.md)
- [Self-checking testbench](../../verification/cores/single_cycle/tb/instruction_memory_tb.sv)
- [Actual verification record](docs/experiments/instruction_memory/verification.md)

### Run

From the repository root, with Icarus Verilog installed:

```bash
bash scripts/simulation/single_cycle/run_imem_tb.sh
```

For Vivado XSim and out-of-context synthesis:

```bash
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_imem_xsim.sh
bash scripts/synthesis/single_cycle/run_imem_synth.sh
```

The scripts locate sources relative to their own directory. Generated waveforms and tool outputs are stored in `build/single_cycle/`, and selected logs in `docs/experiments/instruction_memory/`.

### Status

Icarus Verilog 11.0 and XSim 2024.1.1 each passed all 40 behavioral checks in four memory configurations. Icarus additionally rejected all three tested illegal parameter configurations. VCD, WDB and WCFG waveforms were saved. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1. The 256-word test image uses 22 logic LUTs, 0 FFs and 0 BRAMs. The standalone combinational design has no user timing constraints, so WNS/TNS are NA; full-core timing remains to be verified. The ROM's combinational read is required by the single-cycle architecture.

## Program Counter (PC)

The independent 32-bit program counter uses a parameterized RESET_VECTOR (default 0x00000000). It samples the externally selected next_pc on the rising edge of clk when pc_en is asserted. The active-high synchronous rst has priority over pc_en. Next-address calculation and selection reside in the external fetch datapath.

- [RTL](../../rtl/common/frontend/program_counter.sv)
- [Interface and design specification](docs/specifications/program_counter.md)
- [Self-checking testbench](../../verification/cores/single_cycle/tb/program_counter_tb.sv)
- [Actual verification record](docs/experiments/program_counter/verification.md)

### Run

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_pc_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_pc_xsim.sh
bash scripts/synthesis/single_cycle/run_pc_synth.sh
```

Generated waveforms and tool outputs are stored in `build/single_cycle/program_counter/`, with selected logs in `docs/experiments/program_counter/`.

### Status

Icarus Verilog 11.0 and XSim 2024.1.1 each passed 33 behavioral checks across the default and relocated reset vectors. VCD, WDB and WCFG waveforms were saved. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 with 32 FDRE flip-flops, 0 LUTs and 0 BRAMs for the default reset vector. The standalone PC has no specified clock or I/O timing constraints; full-core timing requires integration and implementation.

## Instruction Fetch Integration

The core-side instruction_fetch reuses the program counter, computes PC+4, and connects to an independent instruction_memory through the v0.1 byte-address, read-data and access-fault interface. The integration top exposes the current PC, instruction, fetch_valid, IMEM fault and halted status. Fetch enable controls sequential PC advancement; an access fault immediately invalidates the fetch and latches a halt on the next rising edge. Synchronous reset restores the reset vector and clears the halt.

- [Core-side instruction fetch RTL](../../rtl/cores/rv32/single_cycle/core/instruction_fetch.sv)
- [Integration top](../../rtl/cores/rv32/single_cycle/top/instruction_fetch_top.sv)
- [Architecture mapping](docs/architecture/instruction_fetch.md)
- [Interface and design specification](docs/specifications/instruction_fetch.md)
- [Self-checking integration testbench](../../verification/cores/single_cycle/tb/instruction_fetch_tb.sv)
- [Actual verification record](docs/experiments/instruction_fetch/verification.md)

### Run

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_fetch_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_fetch_xsim.sh
bash scripts/synthesis/single_cycle/run_fetch_synth.sh
```

Generated waveforms and tool outputs are stored in `build/single_cycle/instruction_fetch/`, with selected logs in `docs/experiments/instruction_fetch/`.

### Status

Icarus Verilog 11.0 and XSim 2024.1.1 each passed 314 integration checks across four IMEM configurations and an external fault-response case, including all 256 words of the default image. VCD, WDB and WCFG waveforms were saved. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1. The default configuration and test image use 19 logic LUTs, 31 FDRE flip-flops, 8 CARRY4 primitives and 0 BRAMs after optimization. Full-core timing requires integration and implementation.

## Register File (RF)

The register file provides 32 architectural 32-bit integer registers, two independent combinational reads addressed by rs1 and rs2, and a rising-edge synchronous write addressed by rd with wb_data and reg_write. Reads of x0 return zero, and writes to x0 are blocked. Ordinary registers have no reset or initialization process; the core supplies a qualified write enable. The memory inference style allows distributed RAM implementation.

- [RTL](../../rtl/common/register_file/register_file.sv)
- [Interface and design specification](docs/specifications/register_file.md)
- [Self-checking testbench](../../verification/cores/single_cycle/tb/register_file_tb.sv)
- [Actual verification record](docs/experiments/register_file/verification.md)

### Run

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_rf_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_rf_xsim.sh
bash scripts/synthesis/single_cycle/run_rf_synth.sh
```

Generated waveforms and tool outputs are stored in `build/single_cycle/register_file/`, with selected logs in `docs/experiments/register_file/`.

### Status

Icarus Verilog 11.0 and XSim 2024.1.1 each passed 1114 behavioral checks, including every ordered read-address pair. VCD, WDB and WCFG waveforms were saved. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 113 Slice LUTs (65 logic LUTs and 48 distributed RAM LUTs), 0 FFs and 0 BRAMs. The synthesized memory is implemented with distributed RAM primitives. Full-core timing requires integration and implementation.

## Immediate Generator (ImmGen)

The combinational immediate generator accepts a 32-bit instr and three-bit imm_sel, and produces a 32-bit imm. It supports I, S, B, U and J format assembly and sign extension. B and J clear bit 0, U clears the low 12 bits, and IMM_NONE or an undefined select produces zero. The shared imm_sel_pkg establishes the decoder control encoding IMM_NONE=0, IMM_I/S/B/U/J=1/2/3/4/5.

- [RTL](../../rtl/common/immediate/immediate_generator.sv)
- [Shared immediate-select package](../../rtl/common/packages/imm_sel_pkg.sv)
- [Interface and design specification](docs/specifications/immediate_generator.md)
- [Self-checking testbench](../../verification/cores/single_cycle/tb/immediate_generator_tb.sv)
- [Actual verification record](docs/experiments/immediate_generator/verification.md)

### Run

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_immgen_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_immgen_xsim.sh
bash scripts/synthesis/single_cycle/run_immgen_synth.sh
```

Generated waveforms and tool outputs are stored in `build/single_cycle/immediate_generator/`, with selected logs in `docs/experiments/immediate_generator/`.

### Status

Icarus Verilog 11.0 and XSim 2024.1.1 each passed all 205 behavioral checks, covering positive and negative boundaries, immediate-bit placement, shared control encoding and undefined selectors. VCD, WDB and WCFG waveforms were saved. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 32 logic LUTs, 0 FFs and 0 BRAMs. Standalone timing is unconstrained; full-core timing requires integration and implementation.

## Arithmetic Logic Unit (ALU)

The combinational ALU accepts operands a and b and a four-bit alu_op. With XLEN=32 by default, it supports ADD, SUB, AND, OR, XOR, SLL, SRL, SRA, SLT and SLTU. Arithmetic retains the low XLEN result bits, signed and unsigned comparisons use the corresponding interpretations, and the effective shift amount depends on XLEN. The decoder and ALU share the operation constants in alu_op_pkg. Multiplication and division belong to the independent MDU.

- [RTL](../../rtl/common/alu/alu.sv)
- [Shared ALU operation package](../../rtl/common/packages/alu_op_pkg.sv)
- [Interface and design specification](docs/specifications/alu.md)
- [Self-checking testbench](../../verification/cores/single_cycle/tb/alu_tb.sv)
- [Actual verification record](docs/experiments/alu/verification.md)

### Run

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_alu_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_alu_xsim.sh
bash scripts/synthesis/single_cycle/run_alu_synth.sh
```

Generated waveforms and tool outputs are stored in `build/single_cycle/alu/`, with selected logs in `docs/experiments/alu/`.

### Status

Icarus Verilog 11.0 and XSim 2024.1.1 each passed 1534 behavioral checks across XLEN=32, 64, 5 and 1, including 1280 deterministic random operand pairs. VCD, WDB and WCFG waveforms were saved. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 for XLEN=32 using 420 logic LUTs, 24 CARRY4 primitives, 0 FFs, 0 DSPs and 0 BRAMs. The maximum unconstrained synthesized path estimate is 5.135 ns; full-core timing requires integration and implementation.

## Instruction Decoder & Control Unit

The combinational instruction decoder accepts a 32-bit instr and extracts opcode, funct3, funct7, rs1, rs2 and rd. It supports all 40 RV32I base instructions and reuses the ALU and ImmGen control encodings. The decoded outputs include operand and write-back selections, register and memory operation requests, branch and next-PC selections, and independent ECALL and EBREAK stop requests. Illegal encodings clear all side-effect requests. FENCE completes sequentially in the v0.1 in-order memory architecture. The baseline RV32I decoder rejects RV32M, CSR and FENCE.I encodings. The RV32IM decoder extension is described in the integration section below. The core's execution guard qualifies decoded requests before state updates.

- [RTL](../../rtl/common/decoder/instruction_decoder.sv)
- [Shared datapath control package](../../rtl/common/packages/decode_ctrl_pkg.sv)
- [Interface and design specification](docs/specifications/instruction_decoder.md)
- [Complete control signal table](docs/specifications/instruction_decoder_control_table.md)
- [Self-checking testbench](../../verification/cores/single_cycle/tb/instruction_decoder_tb.sv)
- [Actual verification record](docs/experiments/instruction_decoder/verification.md)

### Run

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_decoder_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_decoder_xsim.sh
bash scripts/synthesis/single_cycle/run_decoder_synth.sh
```

Generated waveforms and tool outputs are stored in `build/single_cycle/instruction_decoder/`, with selected logs in `docs/experiments/instruction_decoder/`.

### Status

Icarus Verilog 11.0 and XSim 2024.1.1 each passed 2318 checks, including all 40 base RV32I instructions and exhaustive OP/OP-IMM funct3/funct7 combinations. All 1473 illegal or unsupported encoding cases cleared side-effect requests. VCD, WDB and WCFG waveforms were saved. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 56 logic LUTs, 0 FFs, 0 latches, 0 DSPs and 0 BRAMs. The maximum unconstrained synthesized path estimate is 4.393 ns. Full-core timing and architectural state updates require integration verification.

## Branch Unit

The combinational branch unit receives two 32-bit register operands and the decoder's funct3 and branch_en. It supports BEQ, BNE, BLT, BGE, BLTU and BGEU, with signed or unsigned ordering as required. Reserved funct3 values produce a false condition. The qualified branch_taken output drives the next-PC logic.

- [RTL](../../rtl/cores/rv32/single_cycle/core/branch_unit.sv)
- [Interface and design specification](docs/specifications/branch_unit.md)
- [Self-checking testbench](../../verification/cores/single_cycle/tb/branch_unit_tb.sv)
- [Actual verification record](docs/experiments/branch_unit/verification.md)

### Run

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_branch_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_branch_xsim.sh
bash scripts/synthesis/single_cycle/run_branch_synth.sh
```

Generated waveforms and tool outputs are stored in `build/single_cycle/branch_unit/`, with selected logs in `docs/experiments/branch_unit/`.

### Status

Icarus Verilog 11.0 and XSim 2024.1.1 each passed 1040 checks, including all 64 ordered operand pairs across eight funct3 values and both enable values in the boundary matrix. VCD, WDB and WCFG waveforms were saved. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 72 logic LUTs, 18 CARRY4 primitives, 0 FFs, 0 latches, 0 DSPs and 0 BRAMs. The maximum unconstrained synthesized path estimate is 4.769 ns.

## Next-PC Logic

The combinational next-PC logic receives the shared pc_plus4, current PC, ImmGen offset, ALU result, next_pc_sel and branch_taken. It selects sequential PC+4, the PC-relative branch or JAL target, or the JALR ALU result with bit 0 cleared. A taken control transfer with an unaligned selected target asserts target_misaligned. Untaken branches select sequential PC+4 with no target fault. The existing independent PC register and external execution guard handle the eventual state update. The PC+4 path of the sequential fetch implementation will also feed the write-back mux in the full-core datapath.

- [RTL](../../rtl/cores/rv32/single_cycle/core/next_pc_logic.sv)
- [Interface, design specification and fetch mapping](docs/specifications/next_pc_logic.md)
- [Self-checking testbench](../../verification/cores/single_cycle/tb/next_pc_logic_tb.sv)
- [Actual verification record](docs/experiments/next_pc_logic/verification.md)

### Run

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_next_pc_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_next_pc_xsim.sh
bash scripts/synthesis/single_cycle/run_next_pc_synth.sh
```

Generated waveforms and tool outputs are stored in `build/single_cycle/next_pc_logic/`, with selected logs in `docs/experiments/next_pc_logic/`.

### Status

Icarus Verilog 11.0 and XSim 2024.1.1 each passed 45 checks, including 23 direct tests and 22 encoded-instruction tests connecting the actual Decoder, ImmGen, ALU and Branch Unit. VCD, WDB and WCFG waveforms were saved. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 65 logic LUTs, 8 CARRY4 primitives, 0 FFs, 0 latches, 0 DSPs and 0 BRAMs. The maximum unconstrained synthesized path estimate is 4.570 ns. Full-core fault gating, architectural state updates and timing require integration verification.

## Data Memory (DMEM)

The independent data memory has a default capacity of 256 × 32 bits (1 KiB), with configurable positive DEPTH_WORDS and four-byte-aligned BASE_ADDR (default 0x00000000). It uses byte addresses, combinational read, rising-edge write and four little-endian byte write strobes. Every legal byte address selects its containing word. Disabled or invalid reads return zero, and the full address range check produces dmem_access_fault independently of read and write enables. Each enabled byte updates on the rising edge, preserving unselected bytes. Memory contents are unspecified until written. The LSU supplies lane-aligned write data, strobes, access alignment checks and load extraction; the execution guard supplies qualified enables.

- [RTL](../../rtl/cores/rv32/single_cycle/memory/data_memory.sv)
- [Interface and design specification](docs/specifications/data_memory.md)
- [Self-checking testbench](../../verification/cores/single_cycle/tb/data_memory_tb.sv)
- [Actual verification record](docs/experiments/data_memory/verification.md)

### Run

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_dmem_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_dmem_xsim.sh
bash scripts/synthesis/single_cycle/run_dmem_synth.sh
```

Generated waveforms and tool outputs are stored in `build/single_cycle/data_memory/`, with selected logs in `docs/experiments/data_memory/`.

### Status

Icarus Verilog 11.0 and XSim 2024.1.1 each passed 2753 behavioral checks across four configurations, including all 1060 legal byte addresses, all 16 strobe masks, every enable combination at selected invalid addresses and final readback of all 265 words. Icarus also rejected four invalid parameter configurations. VCD, WDB and WCFG waveforms were saved. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 for default parameters using 179 Slice LUTs (51 logic LUTs and 128 distributed RAM LUTs), 0 FFs, 0 latches, 0 DSPs and 0 BRAMs. The inferred memory comprises 128 RAMS64E primitives and associated multiplexers. The maximum unconstrained synthesized path estimate is 3.953 ns. Full-core execution gating and timing require integration and implementation.

## Load/Store Unit (LSU)

The combinational LSU implements LB, LH, LW, LBU, LHU, SB, SH and SW using the effective byte address from the ALU and raw funct3, mem_read and mem_write from the decoder. It forwards the address to DMEM, selects and extends the load byte or halfword, and aligns store data and byte strobes to little-endian lanes. Halfword and word misalignment are checked independently of final memory enables and read data. Misaligned stores clear byte strobes. The external execution guard qualifies final memory and register write requests using misalign, DMEM range faults and other core fault/stop conditions.

- [RTL](../../rtl/common/lsu/load_store_unit.sv)
- [Interface and design specification](docs/specifications/load_store_unit.md)
- [Self-checking testbench](../../verification/cores/single_cycle/tb/load_store_unit_tb.sv)
- [Actual verification record](docs/experiments/load_store_unit/verification.md)

### Run

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_lsu_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_lsu_xsim.sh
bash scripts/synthesis/single_cycle/run_lsu_synth.sh
```

Generated waveforms and tool outputs are stored in `build/single_cycle/load_store_unit/`, with selected logs in `docs/experiments/load_store_unit/`.

### Status

Icarus Verilog 11.0 and XSim 2024.1.1 each passed 950 checks, including 774 direct LSU checks across data/address boundaries, all funct3 values and request combinations, and 176 checks (88 transactions) with the actual Decoder, ImmGen, ALU, LSU and relocated three-word DMEM. The integrated test verifies the external memory-related execution guard, successful loads and stores, and rejection of misaligned and invalid writes with final memory readback. VCD, WDB and WCFG waveforms were saved. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 96 logic LUTs, 0 FFs, 0 latches, 0 DSPs and 0 BRAMs. The maximum unconstrained synthesized path estimate is 4.213 ns. Full-core state updates, fault/stop handling and timing require further integration verification.

## RV32I Core Integration

The implemented single-cycle system connects independent rv32i_core, instruction_memory and data_memory instances. The Core reuses the validated PC, Decoder, RF, ImmGen, ALU, Branch Unit, Next-PC Logic and LSU, adds operand and write-back multiplexers, and shares one PC+4 adder. The unified execution guard qualifies PC, RF and DMEM updates based on instruction fetch errors, illegal instructions, actual jump target alignment and LSU/DMEM faults. ECALL and EBREAK halt at the issuing PC. Sticky halted/fault/stop_reason and the registered commit trace clear through synchronous reset, while storage contents are retained. This RV32I implementation is retained as an independent baseline. See the RV32IM integration section below.

![Implemented RV32I architecture](docs/architecture/RV32I_Core_Integration_v0.1.png)

- [Implemented architecture and detailed data path](docs/architecture/rv32i_core_integration.md)
- [Core RTL](../../rtl/cores/rv32/single_cycle/core/rv32i_core.sv)
- [System integration top](../../rtl/cores/rv32/single_cycle/top/rv32i_system_top.sv)
- [Interface and design specification](docs/specifications/rv32i_core.md)
- [Self-checking system testbench](../../verification/cores/single_cycle/tb/rv32i_system_top_tb.sv)
- [Test assembly program](../../software/tests/single_cycle/rv32i_core_test.S)
- [Actual verification record](docs/experiments/rv32i_core/verification.md)

### Run

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_rv32i_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_rv32i_xsim.sh
bash scripts/regression/single_cycle/run_rv32i_regression.sh
bash scripts/synthesis/single_cycle/run_rv32i_synth.sh
bash scripts/synthesis/single_cycle/run_rv32i_synth.sh 20
```

With a RISC-V GNU toolchain and Python, regenerate the checked-in test image and independent trace fixture with `bash software/tools/single_cycle/build_rv32i_core_test.sh`. Generated waveforms and tool outputs are stored in `build/single_cycle/rv32i_core/`, with selected logs in `docs/experiments/rv32i_core/`. Regression scripts write to isolated run directories.

### Status

Icarus Verilog 11.0 and XSim 2024.1.1 each passed 232 system checks across 20 scenarios, covering all 40 base RV32I instructions (38 normal commit mnemonics and two system stops), 111 successful dynamic commits, branch outcomes, loops, loads/stores, function calls and fault/reset side-effect protection. All 22 prior-module regression runs passed. VCD, WDB and WCFG waveforms were saved.

Vivado 2024.1.1 out-of-context synthesis of rv32i_system_top with the populated 256-word IMEM and 256-word DMEM at 0x1000 passed on xc7z020clg400-1. The design uses 1342 Slice LUTs (1166 logic LUTs and 176 distributed RAM LUTs), 139 FFs, 64 CARRY4 primitives, 0 latches, 0 DSPs and 0 BRAMs. LUTLP-1 and check_timing report zero combinational loops. The initial 10 ns analysis reference period had WNS -9.631 ns. Resynthesis with a 20 ns (50 MHz) clock constraint met the specified post-synthesis timing constraints (WNS +0.369 ns, WHS +0.283 ns), with identical resource utilization and a critical data path estimate of 19.319 ns. Physical implementation, board verification and the official architectural test suite remain pending.

## Multiply/Divide Unit (MDU)

The independent combinational MDU accepts two 32-bit register operands and the three-bit RV32M funct3 operation encoding. It supports MUL, MULH, MULHSU, MULHU, DIV, DIVU, REM and REMU. Four multiply operations share one sign-selected 33×33 multiplier. The four divide/remainder operations share a 32-stage restoring division chain with progressively sized subtractors, magnitude conversion, sign restoration and architectural division-by-zero/overflow results. The integrated RV32IM Core reuses this MDU.

- [RTL](../../rtl/cores/rv32/single_cycle/core/mdu.sv)
- [Shared MDU operation package](../../rtl/common/packages/mdu_op_pkg.sv)
- [Interface and design specification](docs/specifications/mdu.md)
- [Self-checking testbench](../../verification/cores/single_cycle/tb/mdu_tb.sv)
- [Actual verification record](docs/experiments/mdu/verification.md)

### Run

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_mdu_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_mdu_xsim.sh
bash scripts/synthesis/single_cycle/run_mdu_synth.sh
bash scripts/synthesis/single_cycle/run_mdu_synth.sh 125
```

Generated waveforms and tool outputs are stored in `build/single_cycle/mdu/`, with selected logs in `docs/experiments/mdu/`.

### Status

Icarus Verilog 11.0 and XSim 2024.1.1 each passed 6181 checks, including 34 directed cases, 2048 boundary-matrix checks, 4096 deterministic randomized checks and three invalid-control/recovery checks. VCD, WDB and WCFG waveforms were saved. Vivado 2024.1.1 out-of-context synthesis passed on xc7z020clg400-1 using 1468 logic LUTs, 189 CARRY4 primitives, 4 DSP48E1s, 0 FFs, 0 latches and 0 BRAMs. RTL component statistics and the netlist confirm the shared division chain. Under the original 20 ns input-to-output max-delay budget, the four multiplication modes have synthesized path estimates of 12.269–13.369 ns and meet the budget; the four division/remainder modes have estimates of 102.597–108.088 ns and exceed it. Resynthesis with the 125 ns (8 MHz) reference budget meets the specified delay constraints with WNS +16.912 ns, TNS 0 and identical resource utilization. See the RV32IM integration section for full-system synthesis results. Physical implementation remains pending.

## RV32IM Core Integration

The independent rv32im_core and rv32im_system_top integrate all eight M instructions while retaining the RV32I baseline. The extended decoder reuses the original control logic and selects the MDU execute result through exec_sel and mdu_op. Write-back selects the execution result, load result or PC+4. LSU and JALR use the raw ALU result. The unified execution guard, status and registered Commit Trace are shared with the baseline design. Division by zero and signed division overflow commit their architectural results normally.

- [Core RTL](../../rtl/cores/rv32/single_cycle/core/rv32im_core.sv)
- [Extended decoder RTL](../../rtl/common/decoder/rv32im_instruction_decoder.sv)
- [System top RTL](../../rtl/cores/rv32/single_cycle/top/rv32im_system_top.sv)
- [Implemented architecture](docs/architecture/rv32im_core_integration.md)
- [Design specification](docs/specifications/rv32im_core.md)
- [Extended decoder self-checking testbench](../../verification/cores/single_cycle/tb/rv32im_instruction_decoder_tb.sv)
- [System self-checking testbench](../../verification/cores/single_cycle/tb/rv32im_system_top_tb.sv)
- [Mixed-instruction test program](../../software/tests/single_cycle/rv32im_core_test.S)
- [Actual verification record and synthesis comparison](docs/experiments/rv32im_core/verification.md)

### Run

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_rv32im_decoder_tb.sh
bash scripts/simulation/single_cycle/run_rv32im_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_rv32im_decoder_xsim.sh
bash scripts/simulation/single_cycle/run_rv32im_xsim.sh
bash scripts/regression/single_cycle/run_rv32im_regression.sh
bash scripts/synthesis/single_cycle/run_rv32im_synth.sh 125 rv32i
bash scripts/synthesis/single_cycle/run_rv32im_synth.sh 125 rv32im
```

With the RISC-V GNU toolchain and Python installed, use `bash software/tools/single_cycle/build_rv32im_core_test.sh` to regenerate the program image and independent trace fixture. Waveforms and generated outputs reside in `build/single_cycle/rv32im_core/`, with selected logs, VCD samples and synthesis reports in `docs/experiments/rv32im_core/`.

### Status

RV32IM Core integration passed 2329 extended-decoder checks and 271 system checks in each simulator, covering all 48 RV32I/M instructions and 19 dynamic M commits. All 26 prior-module and RV32I regression runs passed. Vivado 2024.1.1 synthesized RV32I and RV32IM on xc7z020clg400-1 with the same 125 ns (8 MHz) constraint and instruction image. RV32IM uses 2896 Slice LUTs (including 176 distributed RAM LUTs), 140 FFs, 253 CARRY4 primitives, 4 DSP48E1s, 0 latches and 0 BRAMs. Post-synthesis WNS is +12.339 ns, critical path estimate is 112.349 ns, and zero combinational loops were reported. See the FPGA implementation section below for PYNQ-Z2 placement, routing and bitstream generation.


## System Verification and PYNQ-Z2 FPGA Implementation

The independent FPGA Top reuses the RV32IM Core, IMEM and DMEM, with the board's 125 MHz PHY reference clock on H16 and a Clocking Wizard. BTN0 and LOCKED each pass through a three-stage reset synchronizer. LED0/LED1/LED2/LED3 indicate running, PASS, FAIL and clock ready. The bare-metal program checks arithmetic, branches, calls, memory accesses and M-extension special cases, then loads the signature from DMEM 0x1028 into x31 and executes EBREAK.

- [FPGA Top RTL](../../fpga/pynq_z2/rtl/single_cycle/pynq_z2_top.sv)
- [Board XDC](../../fpga/pynq_z2/constraints/single_cycle/pynq_z2.xdc)
- [Bare-metal self-test](../../software/tests/single_cycle/pynq_z2_self_test.S)
- [Board self-checking testbench](../../verification/cores/single_cycle/tb/pynq_z2_top_tb.sv)
- [Implemented PYNQ-Z2 FPGA architecture](docs/architecture/pynq_z2_implementation.md)
- [PYNQ-Z2 top specification](docs/specifications/pynq_z2_top.md)
- [Final RV32IM control signal table](docs/specifications/rv32im_instruction_decoder_control_table.md)
- [System verification and FPGA implementation record](docs/experiments/pynq_z2/verification.md)
- [PYNQ-Z2 board programming guide](docs/experiments/pynq_z2/board_programming.md)
- [Lab 01 physical board validation record](docs/experiments/pynq_z2/board_validation.md)

### Run

From the repository root. Regenerating the checked-in instruction image requires a RISC-V GNU toolchain and Python.

```bash
bash fpga/pynq_z2/scripts/single_cycle/build_pynq_z2_self_test.sh
bash fpga/pynq_z2/scripts/single_cycle/run_pynq_z2_tb.sh iverilog
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/regression/single_cycle/run_pynq_z2_regression.sh
bash fpga/pynq_z2/scripts/single_cycle/run_pynq_z2_impl.sh 10
bash fpga/pynq_z2/scripts/single_cycle/run_pynq_z2_impl.sh 6.25
```

The implementation script prints its unique run directory. To simulate the actual generated Clocking Wizard IP, pass its `project/pynq_z2.gen/sources_1/ip/pynq_z2_clk_wiz` directory and corresponding CPU clock period (ns) to `bash fpga/pynq_z2/scripts/single_cycle/run_pynq_z2_tb.sh xsim <IP_DIRECTORY> <PERIOD_NS>`. The bitstream and generated outputs reside in the Git-ignored `build/pynq_z2/single_cycle/` directory.

### Status

All 30 prior-module and core regression runs passed, with 19359 self-checks in each simulator. The board testbench passed 27 status checks and 392 reference trace observations, verifying the actual Clocking Wizard 100 ns and 160 ns clocks, PASS/FAIL signature, reset, exceptions and timeout.

The initial 10 MHz routed design had setup WNS -12.234 ns and failed timing. The final 6.25 MHz (160 ns) fully routed design has setup WNS +14.480 ns, hold WHS +0.122 ns, zero TNS/THS, zero unconstrained internal endpoints, and zero DRC errors or critical warnings. It uses 2760 Slice LUTs (including 172 LUTRAM LUTs), 97 FFs, 256 CARRY4 primitives, 4 DSP48E1s, 0 BRAMs and 1 MMCM. Final bitstream generation completed. On 2026-12-20, USB-JTAG programming and configuration readback passed. The user confirmed LED1 and LED3 on, all four LEDs off while BTN0 was held, and PASS restored after release. Lab 01 physical board validation passed.
