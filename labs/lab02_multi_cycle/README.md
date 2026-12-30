[English](README.md) | [简体中文](README.zh-CN.md)

# Lab 02 — RV32IM Multi-Cycle CPU

Run commands from the repository root. `make sim CORE=multi_cycle` · `make regression CORE=multi_cycle` · [RTL](../../configs/multi_cycle/rtl.f) · [Migration checks](../../docs/verification/repository_refactoring.md)

Lab 03 [CoreMark RTL simulation](../../reports/coremark/README.md) (Chinese) uses `make coremark CORE=multi_cycle`. The performance run achieved 29.31 iterations/s at a modeled 50 MHz. The benchmark memory configuration was tested in simulation only.

A single-issue, in-order 32-bit RISC-V CPU. One instruction runs at a time. A 20-state controller shares one ALU across the execution stages, with separate synchronous block memories for instructions and data. The target FPGA is PYNQ-Z2 (xc7z020clg400-1).

**Status: the 50 MHz board implementation meets all timing constraints and DRC, and its self-test passes on the board. 100 MHz timing is not met.**

- [Specification](#specification)
- [Architecture](#architecture)
- [Directory layout](#directory-layout)
- [Quick start](#quick-start)
- [Verification](#verification)
- [Implementation results](#implementation-results)
- [Limitations](#limitations)
- [Documentation](#documentation)

## Specification

| Item | Description |
|---|---|
| Instructions | 46 retiring instructions: 38 RV32I (including FENCE) and 8 M. ECALL and EBREAK stop the CPU |
| Not supported | CSRs, exception vectors, interrupts, compressed instructions, misaligned accesses, caches |
| Reset | Synchronous active-low rst_n. Reset does not clear data memory |
| Instruction memory | 32 KiB by default, base 0x00000000 |
| Data memory | 32 KiB by default, base 0x00010000. The base must be aligned to the memory size |
| Observation ports | fault_info for the first fault, debug_info for debug state, retire for each committed instruction |

| Instruction class | Cycles |
|---|---:|
| FENCE | 3 |
| Integer operations, stores, branches and jumps | 5 |
| Loads | 7 |
| Multiplication | 10 |
| Ordinary division and remainder | 39 |
| Division by zero or signed overflow | 6 |

| Core and System parameter | Default | Meaning |
|---|---|---|
| RESET_PC | 0 | PC after reset |
| IMEM_BASE, DMEM_BASE | 0, 0x10000 | Memory byte base addresses |
| IMEM_ADDR_WIDTH, DMEM_ADDR_WIDTH | 13, 13 | Word index widths |
| ENABLE_M | 0 | Set to 1 for the M extension. At 0, M instructions are illegal |
| ENABLE_BENCH_MMIO | 0 | Reserved for benchmarks. The peripheral is not connected yet |

The System also takes IMEM_INIT_FILE and DMEM_INIT_FILE for memory images. Both default to empty.

## Architecture

| Level | Responsibility |
|---|---|
| [pynq_z2_multicycle_top](../../fpga/pynq_z2/rtl/multi_cycle/pynq_z2_multicycle_top.sv) | 50 MHz clock, button reset, signature check, watchdog and LEDs |
| [rv32im_multicycle_system](../../rtl/cores/rv32/multi_cycle/top/rv32im_multicycle_system.sv) | Connects the Core to both memories and translates addresses |
| [rv32im_multicycle_core](../../rtl/cores/rv32/multi_cycle/core/rv32im_multicycle_core.sv) | Decode, control, datapath, address range checks and fault capture |
| [multicycle_mdu](../../rtl/cores/rv32/multi_cycle/core/multicycle_mdu.sv) | [Multiplier](../../rtl/cores/rv32/multi_cycle/core/multiplier_dsp.sv) with 4 DSPs and 32-iteration [divider](../../rtl/cores/rv32/multi_cycle/core/divider_iterative.sv) |

Shared packages, register file, ALU, immediate generator, PC, decoders and LSU live in [rtl/common](../../rtl/common/). The [source list](../../configs/multi_cycle/rtl.f) uses paths relative to the repository root.

See the [architecture and decision record](docs/architecture/rv32im_multicycle_core.md) and the [interface and state tables](docs/specifications/rv32im_multicycle_core.md).

## Directory layout

```text
rtl/cores/rv32/multi_cycle/
configs/multi_cycle/
verification/cores/multi_cycle/
software/tests/multi_cycle/
scripts/{simulation,regression,synthesis}/multi_cycle/
fpga/pynq_z2/{rtl,constraints,scripts}/multi_cycle/
labs/lab02_multi_cycle/docs/
build/{multi_cycle,pynq_z2/multi_cycle}/
```

## Quick start

Run all commands from the repository root. Each run creates a new directory under build/.

You need Bash, Python 3.9+, GNU RISC-V Binutils (riscv64-unknown-elf), and either Icarus Verilog 11.0 or Vivado/XSim 2024.1. Load the Vivado environment before using it:

```bash
source /path/to/Vivado/2024.1/settings64.sh
```

Run the whole-core integration test and the RV32IM regression. Replace iverilog with xsim to switch simulators:

```bash
bash scripts/simulation/multi_cycle/run_unit_tb.sh rv32im_integration iverilog
bash scripts/regression/multi_cycle/run_rv32im_regression.sh iverilog
```

Run the board simulation and generate the 50 MHz bitstream:

```bash
bash fpga/pynq_z2/scripts/multi_cycle/run_pynq_z2_tb.sh iverilog
bash fpga/pynq_z2/scripts/multi_cycle/run_pynq_z2_impl.sh 50
```

Program the board over JTAG. This configures only the volatile PL and does not write on-board storage:

```bash
vivado -mode batch -source fpga/pynq_z2/scripts/single_cycle/program_pynq_z2.tcl -tclargs /path/to/pynq_z2_multicycle_top.bit
```

LED1 and LED3 on means PASS. LED2 and LED3 on means FAIL. All LEDs are off while BTN0 is held, and the self-test restarts on release.

## Verification

All simulations below pass in XSim 2024.1.1 and Icarus 11.0.

| Item | Scope | Command |
|---|---|---|
| RV32IM retirement comparison | 224 programs and 127,504 commits match an independent Python model | run_rv32im_regression.sh |
| RV32I directed regression | 49 programs, 277 commits | run_rv32i_regression.sh |
| Module and integration tests | See the table below | run_unit_tb.sh |
| Reused modules | Register file, ALU and immediate generator, 2,853 checks | run_reused_units.sh |
| Board simulation | 45 LED checks, 969 commits | run_pynq_z2_tb.sh |

The 224 programs are 78 directed programs, 100 random seeds and 46 riscv-tests programs. Only the first two groups run by default. Adding riscv-tests needs a local checkout and riscv64-unknown-elf-gcc:

```bash
bash scripts/regression/multi_cycle/run_rv32im_regression.sh xsim --suite /path/to/riscv-tests
```

Run a single test with `bash scripts/simulation/multi_cycle/run_unit_tb.sh <name> [xsim|iverilog]`:

| Category | Names |
|---|---|
| Interface | control_pkg |
| Modules | multicycle_decoder, multicycle_lsu, control_unit, datapath, multiplier_dsp, divider_iterative, multicycle_mdu |
| Memories | synchronous_instruction_memory, synchronous_data_memory |
| Whole core | rv32im_multicycle_core, rv32im_multicycle_core_window, rv32im_multicycle_system, rv32im_integration |

The routed netlist functional simulation and the on-board self-test on 2026-12-25 both pass.

## Implementation results

Vivado 2024.1.1, ENABLE_M=1, post-route, times in ns.

| Design | Clock | Setup slack | Hold slack | Result |
|---|---:|---:|---:|---|
| **PYNQ-Z2 board top** | 50 MHz | +0.876 | +0.088 | Met, tested on the board |
| System, out of context | 50 MHz | +1.325 | +0.054 | Met |
| System, out of context | 100 MHz | −5.646 | +0.056 | Setup not met |

The board design uses 1,506 LUTs, 664 FFs, 4 DSP48E1s and 16 RAMB36E1s, with no DRC errors.

Run the out-of-context routes:

```bash
bash scripts/synthesis/multi_cycle/run_step14_route.sh system 50
bash scripts/synthesis/multi_cycle/run_step14_route.sh system 100
```

The [experiment index](docs/experiments/index.md#时序演进) compares timing before and after each change.

## Limitations

- Board setup slack at 50 MHz is below 1 ns and comes from a single implementation run. Recheck timing after changing the RTL or the ROM image.
- The on-board test was a short run on one board and shows only the final PASS signature. The commit trace is checked in simulation only.
- Only the 46 compatible riscv-tests programs were run. The official architectural test suite has not been run.

## Documentation

These documents are in Chinese.

| Document | Contents |
|---|---|
| [Architecture and decisions](docs/architecture/rv32im_multicycle_core.md) | Data flow, design decisions and reasons |
| [Core and System specification](docs/specifications/rv32im_multicycle_core.md) | Interfaces, state table, memories, MDU, faults and retirement |
| [Board top specification](docs/specifications/pynq_z2_multicycle_top.md) | Pins, LEDs, clock, reset and PASS criteria |
| [Board implementation and test record](docs/experiments/pynq_z2_multicycle_top/verification.md) | Simulation, timing, resources, programming and LED results |
| [Experiment index](docs/experiments/index.md) | All records by development step, and timing history |
