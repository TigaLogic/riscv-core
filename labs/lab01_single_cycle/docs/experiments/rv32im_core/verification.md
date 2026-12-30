# RV32IM Core Integration — Verification and Synthesis

- Date: 2026-12-18
- Target: PYNQ-Z2, xc7z020clg400-1
- Tools: Icarus Verilog 11.0, Vivado/XSim 2024.1.1
- Design: rv32im_system_top; RV32I baseline: rv32i_system_top
- [Specification](../../specifications/rv32im_core.md) · [Implemented architecture](../../architecture/rv32im_core_integration.md)

## Functional results

| Test | Icarus Verilog | XSim |
|---|---:|---:|
| Prior-module and RV32I system regression (13 suites each) | 13/13 PASS | 13/13 PASS |
| RV32IM decoder | 2329 PASS | 2329 PASS |
| RV32IM integrated system | 271 PASS | 271 PASS |

All simulation scripts returned exit code 0. Previous-module regression ran in an isolated build copy to retain existing evidence. Each simulator passed 16759 prior-module/RV32I self-checks, and Icarus also rejected seven invalid memory parameter configurations as expected. The [regression summary](logs/regression_summary.txt) records the pass counts and exit status for each suite.

Decoder testing retains the prior 2318 tests (all 40 RV32I mnemonics, exhaustive 2048 OP and OP-IMM funct3/funct7 combinations, 117 other opcode values, invalid fields and side-effect controls). The expected values in the OP sweep include all legal M encodings; 11 additional directed tests exercise eight M controls, rd=0 and indeterminate M fields. [Decoder VCD samples](decoder_vcd_samples.csv) contain 2329 independently inspected output snapshots, checked against fields, reference controls and simulator logs. The unknown destination field has a display-format difference (0X versus X) between the simulators; checks agree.

The [test assembly](../../../../../software/tests/single_cycle/rv32im_core_test.S) was assembled for rv32im/ilp32, linked at address zero, and converted into a 256-word [hex image](../../../../../software/tests/single_cycle/rv32im_core_test.hex). The independent [Python reference](../../../../../software/tests/single_cycle/rv32im_core_reference.py) decodes the instruction image and evaluates arithmetic using integer operations, including signed truncation toward zero. It supplies [166 expected instruction edges](../../../../../software/tests/single_cycle/rv32im_core_expected.txt) across [20 scenarios](../../../../../software/tests/single_cycle/rv32im_core_scenarios.txt), including 146 successful commits and 20 stops/faults. The testbench adds 40 reset checks, 60 sticky-halt checks and five checks for resets interrupting pending store and M instructions (three successful setup instructions and two reset edges). The complete run ends at 813 ns.

Coverage from actual [system VCD samples](vcd_samples.csv) and the assembled instruction disassembly confirms [all 48 mnemonics](instruction_coverage.csv), including the 46 normal commit mnemonics and both system stops, 149 successful dynamic commits, 19 M commits, and all six conditional branch types taken and untaken. The main mixed program commits 115 instructions and stops on EBREAK. Both simulators agree on all 271 checks. Actual VCD sampling cross-checks the reference edges, command controls, registered trace, MDU operands and calculated results, including all six special arithmetic operations and the write suppression for rd=0.

The tests cover ALU-to-MDU, back-to-back MUL→DIV→REM, load-to-MDU, MDU-to-branch, MDU-to-store, MDU-derived JALR base and MDU-derived memory addresses/data. On every checked edge, the system testbench compares the whole RF and DMEM storage for expected changes or preservation. It verifies raw ALU use in LSU/JALR, selected execution and write-back values, x0 suppression, range and alignment checks, reserved encodings after valid M execution, unsupported CSR, ECALL/EBREAK, sticky stop status and reset priority.

### Arithmetic and trace examples

Values below are actual VCD samples from successful M instruction edges. PC and operands/results are hexadecimal. All rows have commit_valid=1 and halted=fault=0.

| PC | Op | rs1 | rs2 | MDU result | Commit destination |
|---|---|---|---|---|---|
| 0000011C | MUL | FFFFFFF9 | 00000003 | FFFFFFEB | x9 |
| 00000120 | DIV | FFFFFFEB | 00000003 | FFFFFFF9 | x10 |
| 00000124 | REM | FFFFFFF9 | 00000003 | FFFFFFFF | x11 |
| 00000128 | MULH | FFFFFFF9 | 00000003 | FFFFFFFF | x12 |
| 0000012C | MULHSU | FFFFFFF9 | FFFFFFFF | FFFFFFF9 | x13 |
| 00000130 | MULHU | FFFFFFFF | FFFFFFFF | FFFFFFFE | x14 |
| 00000134 | DIVU | FFFFFFFF | 00000003 | 55555555 | x15 |
| 00000138 | REMU | FFFFFFFF | 00000003 | 00000000 | x16 |
| 0000013C | MUL | 00000003 | 00000003 | 00000009 | x0, commit_reg_write=0 |
| 0000015C | DIV | 80000000 | FFFFFFFF | 80000000 | x21 |
| 00000160 | REM | 80000000 | FFFFFFFF | 00000000 | x22 |
| 00000164 | DIV | FFFFFFF9 | 00000000 | FFFFFFFF | x23 |
| 00000168 | DIVU | FFFFFFFF | 00000000 | FFFFFFFF | x24 |
| 0000016C | REM | FFFFFFF9 | 00000000 | FFFFFFF9 | x25 |
| 00000170 | REMU | FFFFFFFF | 00000000 | FFFFFFFF | x26 |

## Saved artifacts

The following local paths are relative to the repository root. The VCD, XSim WDB/WCFG and original build outputs are retained under the Git-ignored build directory.

| Artifact | Path | Bytes |
|---|---|---:|
| Decoder VCD | build/legacy/single_cycle/rv32im_core/decoder/iverilog/run.vPAbGSY6/rv32im_instruction_decoder_tb.vcd | 620125 |
| Decoder WDB | build/legacy/single_cycle/rv32im_core/decoder/xsim/run.dUhr6Xdp/rv32im_instruction_decoder_tb.wdb | 291759 |
| Decoder WCFG | build/legacy/single_cycle/rv32im_core/decoder/xsim/run.dUhr6Xdp/rv32im_instruction_decoder_tb.wcfg | 6469 |
| System VCD | build/legacy/single_cycle/rv32im_core/iverilog/run.PPNHy7S1/rv32im_system_top_tb.vcd | 1157571 |
| System WDB | build/legacy/single_cycle/rv32im_core/xsim/run.crRMDtwt/rv32im_system_top_tb.wdb | 2740462 |
| System WCFG | build/legacy/single_cycle/rv32im_core/xsim/run.crRMDtwt/rv32im_system_top_tb.wcfg | 8703 |

Selected original logs are copied into logs/ with .txt extensions. The system [Icarus simulation](logs/iverilog_sim.txt), [XSim simulation](logs/xsim.txt), decoder [Icarus simulation](logs/decoder/iverilog_sim.txt) and [XSim simulation](logs/decoder/xsim.txt) include individual checks. Compilation and elaboration logs are saved alongside them. The original regression suite outputs reside in build/legacy/single_cycle/rv32im_core/regression/run.UZAf118h/. The waveform CSVs and actual mnemonic counts are retained with this record.

## Full-system FPGA synthesis

Both variants completed out-of-context synthesis using Vivado 2024.1.1, the same xc7z020clg400-1 device, 256-word populated IMEM at zero, 256-word DMEM at 0x1000, and a 125 ns (8 MHz) pre-synthesis clock constraint. The combined RV32IM test image is used for both variants to control ROM-content-dependent mapping. The RV32I baseline's functional regression uses its original RV32I program.

| Resource / timing | RV32I | RV32IM | Change (IM − I) |
|---|---:|---:|---:|
| Slice LUTs | 1386 (2.61%) | 2896 (5.44%) | +1510 |
| Logic LUTs | 1210 | 2720 | +1510 |
| Distributed RAM LUTs | 176 | 176 | 0 |
| FFs | 140 | 140 | 0 |
| Latches | 0 | 0 | 0 |
| CARRY4 | 64 | 253 | +189 |
| DSP48E1 | 0 | 4 | +4 |
| BRAM tiles | 0 | 0 | 0 |
| Setup WNS (ns) | +104.574 | +12.339 | −92.235 |
| Setup TNS (ns) | 0 | 0 | 0 |
| Hold WHS (ns) | +0.285 | +0.283 | −0.002 |
| Hold THS (ns) | 0 | 0 | 0 |
| Critical data path (ns) | 20.114 | 112.349 | +92.235 |
| Logic levels | 29 | 221 | +192 |

Both reports meet the specified post-synthesis clock constraints. The RV32IM critical path starts at core/pc_reg/pc_reg[28]/C, traverses instruction decode, RF operand access and the flattened MDU divisor/partial-remainder/quotient networks, and ends at core/rf/regs_reg_r1_0_31_18_23/RAMB_D1/I (distributed RF RAM data input). Its estimated logic and routing delays are 46.252 ns and 66.097 ns. The RV32I path starts at the same PC bit and ends at core/rf/regs_reg_r1_0_31_0_5/RAMB_D1/I, with 5.598 ns logic and 14.516 ns routing. Single-cycle division dominates RV32IM timing. The increase of 189 CARRY4 and four DSP48E1 matches the standalone MDU's mapped arithmetic hardware. Synthesis flattens and redistributes logic across hierarchies, so the total utilization is the comparison basis.

The original [RV32I integration](../rv32i_core/verification.md) remains available, including the prior 20 ns (50 MHz) reference synthesis with 1342 LUTs, 139 FFs, +0.369 ns WNS and 19.319 ns data path estimate. That run used the original RV32I image and a different constraint.

Both new syntheses reported zero errors and zero critical warnings, and nine synthesis warnings (unused immediate-generator instruction bits, masked JALR bit 0 and parallel synthesis criteria). LUTLP-1 found zero violations; check_timing found zero combinational loops, zero latch loops and zero unconstrained internal endpoints. The reports also flag the absent OOC clock-source property (HD.CLK_SRC), one reset input without input delay and 173 output bits without output delays. These are internal clock-path analysis results with estimated routing and clock delays. Board-level I/O constraints and placement/routing are required for final timing signoff.

| Evidence | RV32I 125 ns | RV32IM 125 ns |
|---|---|---|
| Raw synthesis log | [log](logs/synth_rv32i_125ns/vivado_synth.txt) | [log](logs/synth_rv32im_125ns/vivado_synth.txt) |
| Utilization | [report](logs/synth_rv32i_125ns/utilization.rpt) | [report](logs/synth_rv32im_125ns/utilization.rpt) |
| Hierarchical utilization | [report](logs/synth_rv32i_125ns/hierarchical_utilization.rpt) | [report](logs/synth_rv32im_125ns/hierarchical_utilization.rpt) |
| Timing summary | [report](logs/synth_rv32i_125ns/timing_summary.rpt) | [report](logs/synth_rv32im_125ns/timing_summary.rpt) |
| Critical paths | [report](logs/synth_rv32i_125ns/critical_paths.rpt) | [report](logs/synth_rv32im_125ns/critical_paths.rpt) |
| Timing checks | [report](logs/synth_rv32i_125ns/check_timing.rpt) | [report](logs/synth_rv32im_125ns/check_timing.rpt) |
| Loop DRC | [report](logs/synth_rv32i_125ns/combinational_loops.rpt) | [report](logs/synth_rv32im_125ns/combinational_loops.rpt) |
| Clock constraint | [XDC](logs/synth_rv32i_125ns/clock_constraint.xdc) | [XDC](logs/synth_rv32im_125ns/clock_constraint.xdc) |

Original synthesis runs: build/legacy/single_cycle/rv32im_core/synth/run.ge7gpQaT/ (RV32I), build/legacy/single_cycle/rv32im_core/synth/run.lPsa0Vft/ (RV32IM). Checkpoints remain in the corresponding build directories.

## Remaining verification

All reported functional tests and both specified synthesis runs passed. Physical implementation and board timing, PYNQ-Z2 execution, and the official RISC-V architectural test suite remain pending. The next suggested milestone is FPGA implementation and board-level verification of this single-cycle RV32IM core using the 8 MHz reference constraint.
