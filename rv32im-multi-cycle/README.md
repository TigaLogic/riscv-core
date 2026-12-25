[English](README.md) | [简体中文](README.zh-CN.md)

# Lab 02 — RV32IM Multi-Cycle CPU

## PYNQ-Z2 — 50 MHz board implementation

The board top adds a 50 MHz clock, button reset, watchdog and LED status. Routed setup slack is +0.876 ns and hold slack is +0.088 ns. All constraints and DRC pass, and the bitstream is generated. Board simulation passes in XSim and Icarus, and the self-test passes on the routed netlist. On 2026-12-25 the bitstream was programmed over JTAG. The user confirmed the PASS LEDs and the BTN0 restart.

[Specification](docs/specifications/pynq_z2_multicycle_top.md) · [Simulation and implementation results](docs/experiments/pynq_z2_multicycle_top/verification.md) · [Self-test program](verification/programs/pynq_z2_self_test.S)

~~~bash
bash scripts/run_pynq_z2_tb.sh iverilog
bash scripts/run_pynq_z2_impl.sh 50
~~~

## D3 — decoupled first-fault capture

The Core records candidate fault metadata every cycle until the first fault, so the late fault decision drives only the sticky bit and cause. Behavior and cycle counts are unchanged, and traces for all 224 programs match the baseline. The System meets full timing at 50 MHz in an out-of-context route, with +1.325 ns setup and +0.054 ns hold slack. 100 MHz still fails setup by 5.646 ns. A second change to the controller grants was withdrawn because timing got worse.

[Change, checks and routed comparison](docs/experiments/rv32im_multicycle_system/fault_capture/verification.md)

~~~bash
bash docs/experiments/rv32im_multicycle_system/fault_capture/equivalence/run.sh
~~~

## D1 — upper-bit DMEM window check

The DMEM range check now compares only the upper address bits. The base must be aligned to the window size, and synthesis rejects configurations that are not. Retirement traces for all 224 programs match the baseline, with unchanged cycle counts. System setup slack moved from −0.998 to +0.148 ns at 50 MHz and from −9.119 to −5.556 ns at 100 MHz. The 50 MHz run has one hold violation on the rst_n input (−0.145 ns), so neither target meets full timing.

[Change, checks and routed comparison](docs/experiments/rv32im_multicycle_system/dmem_window_check/verification.md) · [Window test](verification/tb/rv32im_multicycle_core_window_tb.sv)

~~~bash
bash scripts/run_unit_tb.sh rv32im_multicycle_core_window xsim
bash scripts/run_unit_tb.sh rv32im_multicycle_core_window iverilog
~~~

## Timing review A–C — baseline before D1

Four independent routed runs reproduced the early Step 14 checks. At the 100 MHz target, the RV32IM System misses setup by 9.119 ns overall and 8.327 ns on internal paths. The current XSim trace matches the previous 127,504 retirements. The proposed first experiment isolates the memory range check. The review itself made no RTL changes. See D1 above for the follow-up.

[Measurements](docs/experiments/rv32im_multicycle_system/timing_abc/verification.md) · [Ranked paths](docs/experiments/rv32im_multicycle_system/timing_abc/critical_paths.md) · [Plan for review](docs/experiments/rv32im_multicycle_system/timing_abc/plan.md)

## Early Step 14 check — 50 and 100 MHz routed baselines

Vivado 2024.1.1 implemented the Core and System separately with ENABLE_M=1. System setup slack was −0.998 ns at 50 MHz and −9.119 ns at 100 MHz. At 50 MHz, 23 internal setup endpoints still failed. The worst internal path ran from IMEM to a control pin on the first-fault instruction register. System hold and pulse-width checks passed at both targets. Timing closure and board frequency remain open.

[Results and critical paths](docs/experiments/rv32im_multicycle_system/step14_baseline/verification.md) · [Batch runner](scripts/run_step14_route.sh)

Run from this directory. Omitting arguments runs these four combinations. Each run stores reports under build/step14_route/ and prints a separate timing status for each target.

~~~bash
bash scripts/run_step14_route.sh system 50
bash scripts/run_step14_route.sh system 100
bash scripts/run_step14_route.sh core 50
bash scripts/run_step14_route.sh core 100
~~~

## Step 12 — RV32IM retirement comparison

XSim and Icarus each passed 78 directed programs, 46 compatible riscv-tests programs and 100 random seeds. Each simulator checked 127,504 retirements, including 114,783 from random programs. Both traces matched byte for byte across 46 retiring mnemonics, 20 states and 35 reachable System transitions. Tests set ENABLE_M=1. The default RV32I regression also passed separately.

[Reference](verification/reference/rv32im.py) · [Monitor](verification/tb/rv32im_regression_tb.sv) · [Cycle checks](verification/assertions/rv32im_checks.svh) · [Coverage, external subset and logs](docs/experiments/rv32im_regression/verification.md)

Run here with Python 3.9+ and GNU RISC-V Binutils. The default run includes directed and random programs. For all 224 programs supply a local riscv-tests checkout and a matching cross GCC.

~~~bash
bash scripts/run_rv32im_regression.sh xsim
bash scripts/run_rv32im_regression.sh iverilog
# Include the external subset
bash scripts/run_rv32im_regression.sh xsim --suite "$RISCV_TESTS"
~~~

## Step 11 — multicycle_mdu integration

Core and System default to ENABLE_M=0 for RV32I, which rejects all eight M encodings. Set ENABLE_M=1 on either top to run RV32IM. XSim and Icarus each checked 21 commits in 306 cycles across all eight M operations. Multiplication took 10 cycles, ordinary division and remainder 39, and exceptional division and remainder 6. The default RV32I regression passed all 49 programs. At 10 ns the standalone RV32IM System used four DSP48E1s and 14 RAMB36E1s with −10.641 ns setup slack and +0.090 ns hold slack.

[MDU](rtl/core/multicycle_mdu.sv) · [Program](verification/programs/step11_mdu.S) · [System test](verification/tb/rv32im_integration_tb.sv) · [Handshake, timing and reproduction](docs/experiments/multicycle_mdu.md)

Run here with GNU RISC-V Binutils and Python 3 for the integration test. Synthesis uses Vivado 2024.1.1.

~~~bash
set -e
for sim in xsim iverilog; do
    bash scripts/run_unit_tb.sh multicycle_mdu "$sim"
    bash scripts/run_unit_tb.sh rv32im_integration "$sim"
    bash scripts/run_rv32i_regression.sh "$sim"
done
bash scripts/run_step07_synth.sh rv32im
~~~

## Step 10 — Standalone divider_iterative

DIV, DIVU, REM and REMU accept at E0, iterate for 32 cycles and register the result at E33. Division by zero and signed overflow complete at E0. XSim and Icarus each passed 400 directed vectors, 4,096 random vectors and four reset cancellations. Standalone Vivado synthesis used 302 LUTs, 138 FFs and zero DSPs. At 10 ns, setup slack was +5.070 ns and hold slack was −0.327 ns. This standalone test used the RV32I Core configuration.

[RTL](rtl/core/divider_iterative.sv) · [Unit test](verification/tb/divider_iterative_tb.sv) · [Cycle checks, synthesis and reproduction](docs/experiments/divider_iterative.md)

~~~bash
bash scripts/run_unit_tb.sh divider_iterative xsim
bash scripts/run_unit_tb.sh divider_iterative iverilog
~~~

## Step 09 — Standalone multiplier_dsp

MUL, MULH, MULHSU and MULHU accept at E0 and produce a registered result with a one-cycle done pulse at E4. XSim and Icarus each passed 400 directed and 4,096 random vectors plus cancellation at each of four stages. Vivado inferred four DSP48E1s. At 10 ns, standalone setup slack was +6.374 ns and hold slack was −0.314 ns. This standalone test used the RV32I Core configuration.

[RTL](rtl/core/multiplier_dsp.sv) · [Unit test](verification/tb/multiplier_dsp_tb.sv) · [Timing, mapping and reproduction](docs/experiments/multiplier_dsp.md)

~~~bash
bash scripts/run_unit_tb.sh multiplier_dsp xsim
bash scripts/run_unit_tb.sh multiplier_dsp iverilog
~~~

## Step 08 — RV32I directed regression

XSim and Icarus each checked 277 commits and 49 expected halts across all 38 retiring mnemonics and 12 branch outcomes. Both traces matched. The Python 3.9+ reference interprets source operands and GNU RISC-V Binutils builds the images. Run from this directory.

[Retirement monitor](verification/tb/rv32i_regression_tb.sv) · [Programs and reference](verification/programs/rv32i_regression.py) · [Coverage, faults and logs](docs/experiments/rv32i_regression.md)

~~~bash
bash scripts/run_rv32i_regression.sh xsim
bash scripts/run_rv32i_regression.sh iverilog
~~~

## Step 07 — RV32I Core and synchronous memory system

The RV32I Core issues byte-addressed requests to separate instruction and data ports. The System connects a 32 KiB synchronous ROM and a 32 KiB synchronous RAM. Step 11 enables M through ENABLE_M. Benchmark MMIO remains pending. XSim and Icarus each retired 23 instructions in 129 cycles, followed by an EBREAK halt at PC 0x60. Both tops passed combinational loop checks and failed 10 ns setup checks after standalone synthesis.

[Core](rtl/core/rv32im_multicycle_core.sv) · [System](rtl/top/rv32im_multicycle_system.sv) · [Smoke program](verification/programs/step07_smoke.S) · [Checks, timing and reproduction](docs/experiments/rv32i_integration.md)

Run in this directory. System simulation builds RV32I/ILP32 images with riscv64-unknown-elf GNU Binutils and Python 3. Synthesis uses Vivado 2024.1.

~~~bash
set -e
for sim in iverilog xsim; do
    bash scripts/run_unit_tb.sh rv32im_multicycle_core "$sim"
    bash scripts/run_unit_tb.sh rv32im_multicycle_system "$sim"
done
bash scripts/run_step07_synth.sh
~~~

## Step 06 — Multi-cycle controller

The controller generates control words, fault events and retirement pulses across 20 logical states. RV32I rejects all eight M instructions in ID. XSim and Icarus each checked 559 edges across 38 retiring RV32I operations, resets, faults and a separate handshake probe. Vivado inferred 92 LUTs and 5 flip-flops. Standalone controller setup and hold checks passed at 10 ns. Step 07 integrates the controller with the RV32I Core.

[control_unit](rtl/core/control_unit.sv) · [control_unit_tb](verification/tb/control_unit_tb.sv) · [Interface, reproduction and synthesis](docs/experiments/control_unit/verification.md)

~~~bash
bash scripts/run_unit_tb.sh control_unit xsim
bash scripts/run_unit_tb.sh control_unit iverilog
~~~

## Step 05 — Multi-cycle datapath

Directed control words exercise the shared ALU, PC and intermediate registers with the decoder, synchronous memories and LSU. XSim and Icarus each passed a 240-edge sequence. Vivado inferred 256 flip-flops and 876 LUTs. Setup and hold failed at 10 ns with zero external delays. Step 06 verifies the controller independently.

[datapath](rtl/core/datapath.sv) · [datapath_tb](verification/tb/datapath_tb.sv) · [Interface, reproduction and synthesis](docs/experiments/datapath/verification.md)

~~~bash
bash scripts/run_unit_tb.sh datapath xsim
bash scripts/run_unit_tb.sh datapath iverilog
~~~

## Step 04 — Synchronous instruction and data memories

IMEM and DMEM default to 32 KiB each. Reads update after the sampling edge and hold when disabled. DMEM returns the old word on byte-masked writes. XSim and Icarus each passed 10 IMEM and 64 DMEM test cycles. Vivado inferred eight RAMB36E1s per memory. Functional netlist simulation checked every address and all 16 masks. Standalone synthesis showed hold violations with a 10 ns clock and zero external delays.

[IMEM](rtl/memory/synchronous_instruction_memory.sv) · [DMEM](rtl/memory/synchronous_data_memory.sv) · [Verification and synthesis](docs/experiments/memory.md)

~~~bash
bash scripts/run_unit_tb.sh synchronous_instruction_memory xsim
bash scripts/run_unit_tb.sh synchronous_data_memory xsim
bash scripts/run_unit_tb.sh synchronous_instruction_memory iverilog
bash scripts/run_unit_tb.sh synchronous_data_memory iverilog
bash scripts/run_memory_synth.sh
~~~

## Step 03 — Decoder and LSU

ENABLE_M defaults to zero. Both configurations share one decode interface. The LSU checks the current effective address in execute and uses saved operands during store and load writeback. XSim and Icarus each passed 135,172 dual-configuration decoder vectors, 898 LSU checks and the contract regression. Vivado standalone synthesis passed.

[multicycle_decoder](rtl/core/multicycle_decoder.sv) · [multicycle_lsu](rtl/core/multicycle_lsu.sv) · [Verification and synthesis](docs/experiments/decode_lsu.md)

~~~bash
bash scripts/run_unit_tb.sh multicycle_decoder xsim
bash scripts/run_unit_tb.sh multicycle_lsu xsim
bash scripts/run_unit_tb.sh multicycle_decoder iverilog
bash scripts/run_unit_tb.sh multicycle_lsu iverilog
~~~

## Step 02 — Reused units

Both architectures use the same three modules and their two encoding packages in [common/rtl](../common/rtl/). XSim and Icarus each passed 2,853 checks and the Step 01 contract regression. Vivado completed separate out-of-context synthesis for each module. Step 05 exercises the shared units in the datapath.

[Register file](docs/experiments/register_file/verification.md) · [ALU](docs/experiments/alu/verification.md) · [Immediate generator](docs/experiments/immediate_generator/verification.md) · [Verification and synthesis](docs/experiments/reused_units.md)

```bash
bash scripts/run_reused_units.sh xsim
bash scripts/run_reused_units.sh iverilog
bash scripts/run_reused_units.sh synth
```

## Step 01

Step 01 freezes the architecture, encodings and port signatures. The contract test uses the real Core and System. The contract test also elaborates the production MDU.

## Architecture

One instruction runs at a time. A 20-state controller shares one ALU across fetch, target calculation, comparison, execution and link writeback. The fixed schedule budgets 3 cycles for FENCE, 5 for ordinary computation, stores and control flow, 7 for loads, 10 for multiplication, 39 for ordinary division/remainder and 6 for early arithmetic exceptions.

The Core uses clk and synchronous active-low rst_n, 32-bit byte addresses, imem_en and dmem_en, 32-bit read/write data and four byte strobes. Three packed outputs carry first-fault information, debug state and pre-edge retirement data. The System connects separate one-cycle synchronous memories. RESET_PC and IMEM_BASE default to zero, DMEM_BASE to 0x10000. Both word index widths default to 13 (32 KiB each). ENABLE_M and ENABLE_BENCH_MMIO default to zero. Set ENABLE_M=1 for the final RV32IM build. Both image paths default to empty.

[Architecture and decisions](docs/architecture/rv32im_multicycle_core.md) · [Interface and state tables](docs/specifications/rv32im_multicycle_core.md) (Chinese)

## Reuse and verification

The source list still reads mdu_op_pkg and decode_ctrl_pkg from Lab 01. The unit runner also uses its testbenches and synthesis scripts. Keep both architectures and common/ side by side. File list entries are relative to this directory. The contract test elaborates the production modules from rtl.f.

[control_pkg.sv](rtl/core/control_pkg.sv) · [multicycle_mdu.sv](rtl/core/multicycle_mdu.sv) · [rtl.f](scripts/rtl.f) · [control_pkg_tb.f](scripts/control_pkg_tb.f) · [control_pkg_tb.sv](verification/tb/control_pkg_tb.sv)

Run from this directory with Vivado 2024.1 on PATH or Icarus Verilog and vvp installed.

```bash
bash scripts/run_control_pkg_tb.sh xsim
bash scripts/run_control_pkg_tb.sh iverilog
```

XSim 2024.1.1 and Icarus 11.0 passed the configuration, encoding, layout and port checks. Each invocation writes to a fresh directory under build/control_pkg/. [Verification record](docs/experiments/control_pkg/verification.md)

The 50 MHz on-board self-test on PYNQ-Z2 (xc7z020clg400-1) passes. 100 MHz timing is not met.
