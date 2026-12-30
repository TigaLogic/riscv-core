[English](README.md) | [简体中文](README.zh-CN.md)

# Lab 03 — RV32IM Five-Stage Pipeline

**Current status**　Tasks 03.1–03.22 are complete. The 50 MHz board self-test (03.21) and CoreMark RTL simulations (03.22) passed. Each section below describes its own stage. See the [task manifest](../../reports/restructuring/task_migration_manifest.md) and [pre-integration note](docs/import/README.md).

The target is a single-issue in-order IF/ID/EX/MEM/WB core with separate synchronous instruction and data memories and a blocking MDU on PYNQ-Z2. The current target is 50 MHz. Timing work toward 100 MHz follows once all functions are complete, without changing the microarchitecture. Tasks 03.1–03.2 cover design. Task 03.3 provides one reusable elastic slot. Task 03.13 integrates the RV32I core. Task 03.16 connects the MDU.

[Architecture](docs/architecture/rv32im_pipeline_core.md) · [Reuse matrix and plan](docs/architecture/task_plan.md) · [Verification record](docs/experiments/pipeline_register/verification.md) (Chinese)

The [pipeline_register](../../rtl/cores/rv32/pipeline5/core/pipeline/pipeline_register.sv) parameter WIDTH defaults to 64 bits. Transfers occur on rising edges with valid and ready high. Synchronous active-low rst_n or flush cancels both sides and clears occupancy. A blocked output holds its payload. An outgoing word can be replaced on the same edge.

Run from the repository root with Icarus and Vivado 2024.1.1 on PATH.

```bash
bash scripts/simulation/pipeline5/run_pipeline_register.sh
```

Both simulators passed 1,024 self-checking cycles. Standalone xc7z020clg400-1 synthesis used 4 LUTs, 65 FFs, zero BRAM and zero DSPs. Timing, board and benchmark validation are pending.

## 03.4 Fetch stage

[fetch_stage](../../rtl/cores/rv32/pipeline5/core/fetch/fetch_stage.sv) starts at RESET_PC=0 by default. Two slots cover outstanding and buffered instructions. Ordered responses retain the request PC. Redirects discard old-path results. Both simulators passed 2,048 cycles with 711 deliveries. Standalone xc7z020clg400-1 synthesis used 153 LUTs, 75 FFs, zero BRAM and zero DSPs.

Run `bash scripts/simulation/pipeline5/run_fetch_stage.sh` from the repository root. [Interface, timing and evidence](docs/experiments/fetch_stage/verification.md) · [Lab 02 RV32I baseline and comparison rules](docs/verification/rv32i_baseline.md) (Chinese)

## 03.5 Decode and register file

[decode_stage](../../rtl/cores/rv32/pipeline5/core/decode/decode_stage.sv) reuses the RV32I decoder, immediate generator and register file to produce the [ID/EX payload](../../rtl/cores/rv32/pipeline5/core/decode/decode_pkg.sv). Each read port independently bypasses a retiring write to a nonzero register. Reads of x0 return zero and writes to x0 are ignored. Older WB writes can commit during ID stalls and flushes. Reset inhibits writes.

Run `bash scripts/simulation/pipeline5/run_decode_stage.sh` from the repository root. Icarus and XSim each passed 131,072 encoding combinations and directed checks. Standalone xc7z020clg400-1 synthesis used 228 LUTs (including 48 memory LUTs), zero FFs, zero BRAM and zero DSPs. [Interface and verification record](docs/experiments/decode_stage/verification.md) (Chinese)

## 03.6 Execute stage

[execute_stage](../../rtl/cores/rv32/pipeline5/core/execute/execute_stage.sv) selects ALU operands, resolves branches and jumps, and checks target and data alignment. Redirects fire when the downstream stage accepts a successful taken transfer. Faults travel in the [EX/MEM payload](../../rtl/cores/rv32/pipeline5/core/execute/execute_pkg.sv) with memory and register writes disabled.

Run `bash scripts/simulation/pipeline5/run_execute_stage.sh` from the repository root. Icarus and XSim each passed 91 vectors and additional checks. Standalone xc7z020clg400-1 synthesis used 760 LUTs, 58 CARRY4s, zero FFs, zero BRAM and zero DSPs. [Interface and verification record](docs/experiments/execute_stage/verification.md) (Chinese)

## 03.7 Memory stage and LSU

[memory_stage](../../rtl/cores/rv32/pipeline5/core/memory/memory_stage.sv) reuses the Lab 01 LSU. [data_memory_adapter](../../rtl/cores/rv32/pipeline5/memory/data_memory_adapter.sv) connects the Lab 02 synchronous RAM. Both default to DMEM_BASE 0x10000 and DMEM_ADDR_WIDTH 13 (8192 words). Each accepted byte-addressed request waits for one read response or store acknowledgment. Backpressure holds the [MEM/WB payload](../../rtl/cores/rv32/pipeline5/core/memory/memory_pkg.sv). Misaligned and out-of-range accesses issue no requests.

Run `bash scripts/simulation/pipeline5/run_memory_stage.sh` from the repository root. Icarus and XSim each passed 173 accesses and 20 fault checks in the default window with 79 RAM writes for 79 stores. Icarus also passed the high address window. Standalone xc7z020clg400-1 synthesis used 204 LUTs and 1 FF for MEM, and 4 LUTs, 1 FF and 8 RAMB36E1s for the adapter with 32 KiB RAM. Neither used DSPs. Core timing is pending. [Interface and verification record](docs/experiments/memory_stage/verification.md) (Chinese)

## 03.8 Writeback and retirement

[writeback_stage](../../rtl/cores/rv32/pipeline5/core/writeback/writeback_stage.sv) retires normal transfers with a 64-bit order starting at zero. Only writes to nonzero destinations drive the RF and ID bypass. A pending fault asserts stop immediately. Once accepted, the first fault stays recorded until reset. Tie commit_ready high when the sink is always available.

Run `bash scripts/simulation/pipeline5/run_writeback_stage.sh` from the repository root. Icarus and XSim each checked 18 retirements, 15 RF writes and 10 fault stops. Standalone xc7z020clg400-1 synthesis used 126 LUTs, 166 FFs, 16 CARRY4s, zero BRAM and zero DSPs. Core timing awaits integration. [Interface and verification record](docs/experiments/writeback_stage/verification.md) (Chinese)

## 03.9 Pipeline validity and control

[pipeline_control](../../rtl/cores/rv32/pipeline5/core/control/pipeline_control.sv) manages four elastic slots. id_hold and ex_hold pause local consumption. WB stop immediately cancels the three younger slots while preserving the MEM/WB fault until acceptance. Younger stores cannot issue requests.

Run `bash scripts/simulation/pipeline5/run_pipeline_control.sh` from the repository root. Icarus and XSim each passed six same-cycle fault/store collisions with zero younger requests or writes. Each randomized run retired 257 instructions with 125 requests and 86 writes. Standalone xc7z020clg400-1 synthesis used 12 LUTs, 725 FFs, zero BRAM and zero DSPs. [Interface and verification record](docs/experiments/pipeline_control/verification.md) (Chinese)

## 03.10 Data forwarding

[forwarding_unit](../../rtl/cores/rv32/pipeline5/core/control/forwarding_unit.sv) connects to [pipeline_control](../../rtl/cores/rv32/pipeline5/core/control/pipeline_control.sv). Each source prioritizes EX/MEM over MEM/WB. A matching load blocks older results. Each resolved operand survives EX stalls until consumption, stop or reset.

Run `bash scripts/simulation/pipeline5/run_forwarding_unit.sh` and `bash scripts/simulation/pipeline5/run_pipeline_control.sh` from the repository root. Icarus and XSim each passed 8,220 unit checks and the stage regression. Standalone xc7z020clg400-1 synthesis used 184 LUTs and 66 FFs for forwarding, and 130 LUTs and 791 FFs for pipeline control including forwarding and four slots. Both used zero BRAM and DSPs. Core timing is pending. [Interface, timing and verification record](docs/experiments/forwarding_unit/verification.md) (Chinese)

## 03.11 ID hazard detection

[hazard_detection](../../rtl/cores/rv32/pipeline5/core/control/hazard_detection.sv) checks actual sources against their newest nonzero writers. A dependent consumer stays in IF/ID until the load transfers to MEM/WB. It may enter ID/EX on that edge and use WB forwarding next cycle. Unused immediate fields and x0 cause no load-use interlock.

Run `bash scripts/simulation/pipeline5/run_hazard_detection.sh` and `bash scripts/simulation/pipeline5/run_pipeline_control.sh` from the repository root. Icarus and XSim each passed 262,144 control and register combinations, 22 decode cases and the stage regression. Standalone xc7z020clg400-1 synthesis used 16 LUTs and zero FFs for detection, and 146 LUTs and 791 FFs for pipeline control including detection. Both used zero BRAM and DSPs. Core timing is pending. [Handshake timing and verification record](docs/experiments/hazard_detection/verification.md) (Chinese)

## 03.12 Jump and branch flush

[branch_flush](../../rtl/cores/rv32/pipeline5/core/control/branch_flush.sv) drains IF/ID and blocks younger instructions from entering ID/EX in the cycle EX redirects. The redirecting instruction itself advances. An older fault in MEM or WB takes priority and cancels a younger jump in EX. With next-cycle instruction responses and no backpressure, a redirect costs 4 empty cycles.

Run `bash scripts/simulation/pipeline5/run_branch_flush.sh` from the repository root. Icarus and XSim each passed 24 scenarios with 100 redirects, 352 retirements and 44 RAM writes, with no wrong-path register or memory side effects. Standalone xc7z020clg400-1 synthesis used 5 LUTs, zero FFs, zero BRAM and zero DSPs. Core timing is pending. [Flush rules, timing and verification record](docs/experiments/branch_flush/verification.md) (Chinese)

## 03.13 RV32I core integration

[rv32im_pipeline_core](../../rtl/cores/rv32/pipeline5/core/rv32im_pipeline_core.sv) connects all stages. [rv32im_pipeline_system](../../rtl/cores/rv32/pipeline5/top/rv32im_pipeline_system.sv) adds the [instruction](../../rtl/cores/rv32/pipeline5/memory/instruction_memory_adapter.sv) and data memory adapters, 32 KiB each by default. At this step the core is RV32I only, and M encodings stop it as illegal instructions.

Run `bash scripts/simulation/pipeline5/run_instruction_memory_adapter.sh`, `bash scripts/regression/pipeline5/run_rv32i_regression.sh` and `bash scripts/synthesis/pipeline5/run_rv32i_synth.sh` from the repository root. The regression needs the riscv64-unknown-elf toolchain. Retirement and actual RAM accesses for the 49 Lab 02 programs match the reference model and the multi-cycle core without stalls, under two random stall patterns and after mid-run resets. Icarus and XSim traces are identical. Without stalls, 277 retirements take 573 cycles, against 1,437 on the multi-cycle core.

Standalone system synthesis used 1,524 LUTs, 1,005 FFs, 8.5 BRAMs and zero DSPs. Post-synthesis WNS at 10 ns is −3.953 ns, so **100 MHz is not met yet**. The critical path runs from forwarding through branch comparison to the fetch request. [Method, results and critical path](docs/experiments/rv32im_pipeline_core/verification.md) · [Instruction adapter record](docs/experiments/instruction_memory_adapter/verification.md) (Chinese)

After standalone routing at 50 MHz, the same system has +1.893 ns setup slack, and register-to-register hold passes. Hold violations remain from the rst_n input port and need a recheck with the synchronized board reset.

## 03.14 Elastic multiplier

[multiplier_pipelined](../../rtl/cores/rv32/pipeline5/core/mdu/multiplier_pipelined.sv) computes MUL, MULH, MULHSU and MULHU in three elastic stages. It accepts one operation per cycle, and an unblocked result can be taken on the third edge after acceptance. A blocked output holds three operations. Flush or reset cancels all work in flight.

Run `bash scripts/simulation/pipeline5/run_multiplier_pipelined.sh` from the repository root. Icarus and XSim each passed 400 back-to-back corner operations and 8,000 cycles of random traffic. Standalone xc7z020clg400-1 synthesis used 4 DSPs, 76 LUTs, 37 FFs and zero BRAM, with +3.056 ns WNS at 10 ns. [Interface, timing and verification record](docs/experiments/multiplier_pipelined/verification.md) (Chinese)

## 03.15 Restoring divider

[divider_restoring](../../rtl/cores/rv32/pipeline5/core/mdu/divider_restoring.sv) computes DIV, DIVU, REM and REMU. STEPS selects 1, 2 or 4 quotient bits per cycle and defaults to 1. A result can be taken on the 35th, 19th or 11th edge after acceptance, or on the second edge for division by zero. A blocked result is held. Flush or reset cancels the operation.

Run `bash scripts/simulation/pipeline5/run_divider_restoring.sh` from the repository root. In all three configurations, Icarus and XSim passed corner, division-by-zero, overflow, per-cycle cancellation and 60,000-cycle random traffic checks. Standalone xc7z020clg400-1 synthesis used 301, 350 and 448 LUTs, with 140 FFs, zero BRAM and zero DSPs each. All three meet 20 ns. STEPS=4 misses 10 ns with −1.957 ns WNS. The core uses STEPS=2. [Interface, configuration comparison and verification record](docs/experiments/divider_restoring/verification.md) (Chinese)

## 03.16 MDU integration

[execution_control](../../rtl/cores/rv32/pipeline5/core/control/execution_control.sv) holds an M instruction in EX, sends a single request to [pipeline_mdu](../../rtl/cores/rv32/pipeline5/core/mdu/pipeline_mdu.sv), and moves the result into EX/MEM when it can be taken. MEM and WB keep draining meanwhile. Without stalls, a multiplication occupies EX for 4 cycles, a division for 20 (two steps per cycle, result on the 19th edge after acceptance) and a division by zero for 3. ENABLE_M defaults to 0 in the core and system. Set it to 1 for M instructions. DIV_STEPS defaults to 2.

Run `bash scripts/simulation/pipeline5/run_pipeline_mdu.sh`, `bash scripts/simulation/pipeline5/run_execution_control.sh`, `bash scripts/regression/pipeline5/run_rv32im_mdu.sh` and `bash scripts/synthesis/pipeline5/run_rv32im_synth.sh` from the repository root. All 2,436 retirements of 66 programs, 14 of them M programs, match the reference model under four stimulus patterns. Icarus and XSim traces are identical. RV32I regression cycle counts are unchanged.

A standalone 50 MHz route of the system with M enabled used 1,873 LUTs, 1,184 FFs, 9 BRAMs and 4 DSPs. Setup slack is +1.399 ns and register-to-register hold passes. The rst_n input port still has hold violations. Post-synthesis WNS at 10 ns is −4.087 ns, so **100 MHz is still not met**. There is no board test yet. [Timing, checks and route record](docs/experiments/execution_control/verification.md) (Chinese)

## 03.17 RV32IM mixed dependence regression

Run `bash scripts/regression/pipeline5/run_rv32im_hazards.sh` from the repository root. Add `--suite /path/to/riscv-tests` to include 46 riscv-tests programs.

With riscv-tests included, all 132,532 retirements of 154 programs match the reference model under four stimulus patterns, and Icarus and XSim traces are identical. The retired instructions cover all 2,098 dependence combinations, with ALU, load, multiply, divide, divide-by-zero and link producers feeding each kind of consumer at distances 1–4. Without stalls, the 46 riscv-tests take 16,061 cycles, against 63,181 in the multi-cycle core's historical record. The RTL is unchanged in this step. Task 03.18 covers random instruction streams. [Programs, coverage and mutation record](docs/experiments/rv32im_hazard_regression/verification.md) (Chinese)

## 03.18 Random differential test, assertions and RAM writes

Run `bash scripts/regression/pipeline5/run_rv32im_random.sh` from the repository root. It takes about 10 minutes. The default is the 100 Lab 02 random seeds plus 100 new hazard-heavy seeds. Use `--first` and `--seeds` to choose others.

All 815,228 retirements under four stimulus patterns, every RAM access and the final data memory match the reference model. Icarus and XSim logs are identical. The [assertions](../../verification/cores/pipeline5/assertions/pipeline_checks.svh) check the pipeline slots, fetch and retirement order, the operands EX actually used and fault cancellation. Every core regression now enables them. Each of the 59,190 actual RAM writes pairs with one retired store, and the array itself is checked after every write and after each halt. Without stalls, the 100 Lab 02 seeds take 320,131 cycles, against 843,280 in the multi-cycle core's historical record. The RTL is unchanged in this step, and there is no board test yet. [Programs, assertions and mutation record](docs/experiments/rv32im_random_regression/verification.md) (Chinese)

## 03.19 XSim waveforms and first-mismatch location

From the repository root, run `bash scripts/regression/pipeline5/run_rv32im_waves.sh`. It produces seven waveforms: steady flow, forwarding, load-use, redirect, MDU, back-pressure and fault stop. Each has a WDB, WCFG, VCD and drawing, and its timing is checked cycle by cycle.

When a regression fails, run `bash scripts/regression/pipeline5/locate_first_mismatch.sh RUN_DIR`. The script reports the first wrong instruction, the wrong field and the writers of its source registers. It then replays that program alone with the same stalls in both simulators and saves a marked XSim waveform. All six injected errors were located and reproduced. The RTL is unchanged in this step and has not been tested on the board. [Waveform, location and check record](docs/experiments/rv32im_waveforms/verification.md) (Chinese)

## 03.20 PYNQ-Z2 implementation at 50 MHz

[pynq_z2_pipeline_top](../../fpga/pynq_z2/rtl/pipeline5/pynq_z2_pipeline_top.sv) adds the clock, button reset and LEDs to the system. Its pins and self-test program are those of the multi-cycle core. From the repository root, run `bash fpga/pynq_z2/scripts/pipeline5/run_pynq_z2_impl.sh 50` for synthesis, routing, checks and a netlist self-test. It does not program a board.

The routed board design meets 50 MHz with +1.805 ns setup and +0.098 ns hold slack, and DRC reports no errors or critical warnings. It uses 1,830 LUTs, 797 FFs, 16 BRAMs and 4 DSPs. The rst_n hold violations of the standalone route do not appear on the board design. The simulated self-test takes 690 cycles, against 1,868 in the multi-cycle core. The worst path still runs from forwarding through branch comparison to fetch, so **100 MHz is still not met**. [Specification](docs/specifications/pynq_z2_pipeline_top.md) · [Implementation and path record](docs/experiments/pynq_z2_pipeline_top/verification.md) (Chinese)

## 03.21 PYNQ-Z2 hardware validation

On 2026-12-29, Vivado 2024.1.1 loaded the 50 MHz self-test bitstream into the PL of one PYNQ-Z2 via JTAG. DONE and EOS were high and the CRC error flag was clear. The user confirmed that only LD3 and LD1 lit after programming, all four LEDs went dark while BTN0 was held, and LD3 and LD1 lit again on release. The self-test and restart passed (1010 → 0000 → 1010). [Hardware record and logs](docs/experiments/pynq_z2_pipeline_top/hardware_2026-12-29/verification.md) (Chinese)

## 03.22 CoreMark and division microbenchmark

`make coremark CORE=pipeline5` defaults to DIV_STEPS=2. Run `make coremark` to compare the three cores and pipeline settings of 1, 2 and 4 steps. Both seed sets passed the 10-second and CRC checks. The pipeline used about 596,174 cycles per performance iteration, or 83.87 iterations/s at a modeled 50 MHz and 1.925 CPI. No division instructions retired in the timing interval. All three settings gave identical results. A separate loop with 256 divide/remainder instructions and checks took 9,853, 5,757 and 3,709 cycles respectively. These measurements cover RTL simulation only. [Commands and results](../../reports/coremark/README.md) (Chinese)
