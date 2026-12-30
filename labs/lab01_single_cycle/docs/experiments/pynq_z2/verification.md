# System Verification and PYNQ-Z2 FPGA Implementation

- Date: 2026-12-18
- Target: PYNQ-Z2 / xc7z020clg400-1
- Tool versions: Icarus Verilog 11.0, Vivado / XSim 2024.1.1
- [Implemented FPGA architecture](../../architecture/pynq_z2_implementation.md)
- [Board specification and pin sources](../../specifications/pynq_z2_top.md)
- [Final RV32IM control signal table](../../specifications/rv32im_instruction_decoder_control_table.md)

## System regression

The complete regression runs the original independent module, integrated RV32I and integrated RV32IM tests on isolated copies of the RTL and fixtures, preserving all historical module reports.

| Suite | Icarus checks | XSim checks |
|---|---:|---:|
| Instruction Memory | 40 | 40 |
| Program Counter | 33 | 33 |
| Instruction Fetch | 314 | 314 |
| Register File | 1114 | 1114 |
| Immediate Generator | 205 | 205 |
| ALU | 1534 | 1534 |
| RV32I Decoder | 2318 | 2318 |
| Branch Unit | 1040 | 1040 |
| Next-PC Logic | 45 | 45 |
| Data Memory | 2753 | 2753 |
| Load/Store Unit | 950 | 950 |
| MDU | 6181 | 6181 |
| RV32I Core | 232 | 232 |
| RV32IM Decoder | 2329 | 2329 |
| RV32IM Core | 271 | 271 |
| **Total** | **19359** | **19359** |

All 30 suite runs returned zero and completed their self-checks. Icarus also correctly rejected seven illegal memory configurations. The successful [regression summary](logs/regression_summary.txt) is copied from build/legacy/single_cycle/pynq_z2/regression/run.IeoM43tB/summary.log. Each suite has its complete individual log and waveforms in that build directory. The first run (build/legacy/single_cycle/pynq_z2/regression/run.qkQeBfri/) completed the Icarus suites but XSim failed to start its Tcl simulation in the restricted tool environment. Running the same suites with normal tool access recovered all 15 XSim runs.

The existing RV32IM core test verifies all 48 base and M-extension instruction mnemonics across 20 stop/fault scenarios and 149 successful dynamic commits. It includes 19 M commits, all six branch conditions taken/untaken, loops, function calls, memory lanes and errors, arithmetic special cases, illegal instructions, ECALL/EBREAK, reset and sticky stop behavior. Every checked edge compares register and data-memory state and registered Commit Trace to the independent instruction reference. The [previous coverage and trace record](../rv32im_core/verification.md) describes these unchanged test fixtures.

The consolidated 48-row control signal table was checked numerically against the validated decoder VCD samples, including execute selection, MDU operation, all datapath controls and side-effect requests.

## Initial board-level functional simulation

The checked-in [bare-metal assembly](../../../../../software/tests/single_cycle/pynq_z2_self_test.S) assembles into 195 static instructions padded to a 256-word ROM. The [reference generator](../../../../../software/tests/single_cycle/pynq_z2_self_test_reference.py) reuses the independent instruction oracle and verifies 195 successful dynamic commits followed by one EBREAK, all 47 non-ECALL RV32I/M mnemonics, all six branch outcomes in both directions, and the final x31 value and memory signature. The remaining ECALL mnemonic is exercised separately in the board testbench and full system regression.

| Board test | Measured CPU period | Status |
|---|---:|---|
| Icarus with functional Wizard model | 100.000 ns | 27/27 PASS |
| XSim with generated 10 MHz Wizard | 100.000 ns | 27/27 PASS |
| XSim with generated 6.25 MHz Wizard | 160.000 ns | 27/27 PASS |

Each run compares all 196 reference edges twice (392 trace observations), including final initialized registers and DMEM words, and checks reset, expected status and repeated execution after failure. Negative cases exercise the real assembly failure routine, EBREAK without PASS signature, ECALL, illegal instruction and an infinite loop triggering the 4096-cycle watchdog. In all three runs, LED outputs match the specified PASS (1010), FAIL (1100), running (1001) and reset (0000) states.

The main program stores the PASS signature at address 0x1028, then loads x31 at PC 0x2dc and stops at EBREAK (PC 0x2e0). Actual trace rows 195 and 196 show successful x31=0x600DCAFE commit and stop_reason=10 with commit_valid=0. The final DMEM words at 0x1000, 0x1004 and 0x1028 are FFFF0301, FFFFFFEB and 600DCAFE. The explicit failure program stores BAD00BAD at 0x1028. The post-failure restart recomputes the successful test results.

Selected logs retain each trace observation and LED check.

- [Icarus simulation](logs/iverilog_initial/sim.txt)
- [XSim 10 MHz simulation](logs/xsim_100ns_initial/sim.txt)
- [XSim 6.25 MHz simulation](logs/xsim_160ns_initial/sim.txt)

Generated waveforms (paths relative to the repository root) remain local under build/:

| Waveform | File |
|---|---|
| Icarus VCD | build/legacy/single_cycle/pynq_z2/iverilog/run.pdNqzUHM/pynq_z2_top_tb.vcd |
| XSim 10 MHz | build/legacy/single_cycle/pynq_z2/xsim/run.WBKlnFN7/pynq_z2_top_tb.wdb / .wcfg |
| XSim 6.25 MHz | build/legacy/single_cycle/pynq_z2/xsim/run.tVhpl22r/pynq_z2_top_tb.wdb / .wcfg |

Both XSim runs simulate the actual generated Clocking Wizard wrapper and unisims 7-series MMCM, with no physical board connected. The Icarus model is verification-only. The software and FPGA top tests use the same ROM image that synthesis reads.

## Final board-wrapper verification

The first 6.25 MHz routed run met the timing and DRC gates and generated a bitstream. The methodology report identified a multi-input LUT on the asynchronous reset presets and the duplicate primary clock definitions in the wrapper and Wizard. The board wrapper was revised to synchronize BTN0 and LOCKED separately before ORing their synchronized outputs, with the Wizard IP supplying the primary clock constraint. The core RTL, memory modules, decoded controls and self-test program remain identical.

The final board wrapper was retested on both simulators. Icarus passed all 27 checks using its functional 100 ns model, and XSim passed all 27 checks using the generated 160 ns MMCM output. The 392 Commit Trace observations, final register state assertions and signature checks agreed with the initial simulations. Both reset chains are verified for their independent three-edge release behavior.

- [Final Icarus log](logs/iverilog/sim.txt) — build/legacy/single_cycle/pynq_z2/iverilog/run.m1dKBwat/pynq_z2_top_tb.vcd
- [Final XSim log](logs/xsim_160ns/sim.txt) — build/legacy/single_cycle/pynq_z2/xsim/run.bJ42oNUx/pynq_z2_top_tb.wdb and .wcfg

The final initialized RF state, reconstructed from actual final XSim trace writes and checked against the physical RF in the testbench, is listed below. Registers without writes retain their prior unspecified contents, consistent with the existing architectural reset semantics. x0 is hardwired to zero.

| Register | Value | Register | Value |
|---|---|---|---|
| x0 | 00000000 | x1 | 000001F0 |
| x5 | 600DCAFE | x6 | FFFFFFEB |
| x7 | FFFFFFF9 | x8 | 00001000 |
| x9 | FFFFFFF9 | x18 | 00000003 |
| x19 | FFFFFFFF | x20 | 0000001F |
| x21 | 00000000 | x22 | 00000010 |
| x28 | 80000000 | x31 | 600DCAFE |

## Final routed FPGA implementation

Vivado 2024.1.1 used the board project's part xc7z020clg400-1 and the actual bare-metal ROM. The [final synthesis run](logs/implementation_6.25mhz/synthesis_run.txt) confirms that the ROM hex initialization was read successfully. Both the specified 125 MHz reference clock and the derived CPU clock are present in the routed [clock report](logs/implementation_6.25mhz/clocks.rpt).

The 10 MHz (100 ns) initial implementation was fully routed with the original board wrapper, but failed setup timing. The synthesis estimate was −12.839 ns WNS; the actual routed WNS was −12.234 ns with 100 failing setup endpoints and −1160.187 ns TNS. The script returned exit code 3 and withheld bitstream generation as designed. The [initial timing report](logs/implementation_10mhz/timing_summary.rpt), [critical paths](logs/implementation_10mhz/setup_paths.rpt), [route status](logs/implementation_10mhz/route_status.rpt) and [qualification result](logs/implementation_10mhz/implementation_result.txt) retain the measured outcome.

The 6.25 MHz (160 ns) alternative was selected with margin for the long single-cycle combinational division path when placement estimates at 10 MHz were negative. The first 6.25 MHz implementation passed setup/hold with +15.489/+0.122 ns slack, then the reset and primary clock constraint revisions described above were implemented at the same frequency.

| Routed implementation | Initial 10 MHz | Initial 6.25 MHz | Final 6.25 MHz |
|---|---:|---:|---:|
| Setup WNS (ns) | −12.234 | +15.489 | +14.480 |
| Setup TNS (ns) | −1160.187 | 0 | 0 |
| Hold WHS (ns) | +0.122 | +0.122 | +0.122 |
| Critical data path (ns) | 111.640 | 143.893 | 144.994 |
| Slice LUTs | 3179 | 2759 | 2760 |
| FFs | 111 | 94 | 97 |
| DSPs | 4 | 4 | 4 |
| DRC errors / critical warnings | 0 / 0 | 0 / 0 | 0 / 0 |
| Routing errors | 0 | 0 | 0 |
| Bitstream | Withheld | Generated, superseded | Generated, final |

The different clock targets produce different physical optimization and routing results, as seen in both resource usage and data-path delay. The final reset synchronizer adjustment adds three FFs. Initial route evidence is retained under [10 MHz](logs/implementation_10mhz/timing_summary.rpt) and [6.25 MHz](logs/implementation_6.25mhz_initial/timing_summary.rpt), including the [initial methodology report](logs/implementation_6.25mhz_initial/methodology.rpt). Initial implementation build directories are build/legacy/single_cycle/pynq_z2/implementation/run.10MHz.8OObIX0s and build/legacy/single_cycle/pynq_z2/implementation/run.6.25MHz.cdBmXjqP. Only the final bitstream is designated for board testing.

The final routed design is qualified at **6.25 MHz**.

| Metric | Actual result |
|---|---:|
| CPU period | 160.000 ns |
| Setup WNS | +14.480 ns |
| Setup TNS / failing endpoints | 0.000 ns / 0 |
| Hold WHS | +0.122 ns |
| Hold THS / failing endpoints | 0.000 ns / 0 |
| Pulse-width WPWS | +2.000 ns |
| Pulse-width TPWS / failing endpoints | 0.000 ns / 0 |
| Unconstrained internal endpoints | 0 |
| Combinational loops / latch loops | 0 / 0 |
| Fully routed nets | 3433 / 3433 |
| Nets with routing errors | 0 |
| DRC errors / critical warnings | 0 / 0 |

The [critical setup path](logs/implementation_6.25mhz/setup_paths.rpt) runs from system/core/pc_reg/pc_reg[29]/C to system/core/rf/regs_reg_r1_0_31_12_17/RAMC_D1/I through IMEM, register operand read and flattened MDU partial-remainder logic. The routed data path delay is 144.994 ns, comprising 44.189 ns logic (30.476%) and 100.805 ns routing (69.524%), with 186 logic levels. The worst hold path is between the first two stages of the button synchronizer and has 0.197 ns data delay and +0.122 ns hold slack.

### Final resource use

| Resource | Used | Device capacity |
|---|---:|---:|
| Slice LUT | 2760 | 53200 |
| Logic LUT | 2588 | 53200 |
| LUTRAM LUT | 172 | 17400 |
| FF | 97 | 106400 |
| Latch | 0 | — |
| CARRY4 | 256 | — |
| DSP48E1 | 4 | 220 |
| BRAM tile | 0 | 140 |
| MMCM | 1 | 4 |
| BUFGCTRL | 2 | 32 |

The 2760 Slice LUTs comprise 2588 logic LUTs and 172 distributed RAM LUTs. The RF and DMEM retain distributed RAM inference, and DSPs implement the combinational multiply unit. The board wrapper consumes the trace fields used by its signature monitor; synthesis removes unused trace outputs.

### Design-rule and methodology inspection

The [DRC report](logs/implementation_6.25mhz/drc.rpt) has 17 warnings and no error or critical warning: eight DPIP-1, four DPOP-1 and four DPOP-2 recommendations for additional DSP pipeline registers, and one ZPS7-1 warning for absence of a PS7 instance. The DSP recommendations would change the prescribed single-cycle execution latency. The standalone PL design uses the external board reference clock and no PS7 data-path connection. The bitstream command repeated the DRC checks and completed successfully with the same 17 warnings. No design-rule severity was modified.

The [final methodology report](logs/implementation_6.25mhz/methodology.rpt) retains only four SYNTH-10 warnings for the wide multiplier decomposed into four DSP blocks. The initial LUTAR-1 and XDCC-1/XDCC-7 warnings were resolved by the two separate reset synchronizers and using the Wizard's primary clock constraint. The [CDC report](logs/implementation_6.25mhz/cdc.rpt) records the three-stage button reset synchronizer as CDC-9 informational. Both reset chains are marked ASYNC_REG.

The [timing check](logs/implementation_6.25mhz/check_timing.rpt) shows zero unconstrained internal endpoints, missing clocks, multiple clocks, generated-clock errors, combinational or latch loops. BTN0 and four LED bits are intentional asynchronous inputs/outputs excluded by the board XDC's explicit false paths; the report confirms one reset input and four LED outputs with user false paths, and zero other missing I/O delays. All CPU clocked paths remain timed.

### Saved final Bitstream

Final local implementation directory (relative to the repository root):

```text
build/legacy/single_cycle/pynq_z2/implementation/run.6.25MHz.vBgLl3yP/
```

Download **pynq_z2_top.bit** from this directory. It passed the timing/DRC gate, full routing and Vivado bitstream generation. [SHA-256 manifest](logs/implementation_6.25mhz/bitstream.sha256) records:

```text
420e54233b4a08c82b5656e8c336b8fb44362af21b4057f2a8a4c8b67537a76b
```

The local routed checkpoint and Clocking Wizard-generated project are retained in the same run directory. The generated bitstream and project remain Git-ignored. Reproduce the final design and its actual IP simulation with:

```bash
source /path/to/Vivado/2024.1/settings64.sh
bash fpga/pynq_z2/scripts/single_cycle/run_pynq_z2_impl.sh 6.25
# Substitute the implementation directory printed by the command.
bash fpga/pynq_z2/scripts/single_cycle/run_pynq_z2_tb.sh xsim <RUN_DIR>/project/pynq_z2.gen/sources_1/ip/pynq_z2_clk_wiz 160
```

Selected final evidence:

| Report | Location |
|---|---|
| Full implementation log | [Vivado](logs/implementation_6.25mhz/vivado.txt) |
| Synthesis utilization and timing | [Utilization](logs/implementation_6.25mhz/synthesis_utilization.rpt), [Timing](logs/implementation_6.25mhz/synthesis_timing.rpt) |
| Routed utilization | [Total](logs/implementation_6.25mhz/utilization.rpt), [Hierarchical](logs/implementation_6.25mhz/hierarchical_utilization.rpt) |
| Routed timing | [Summary](logs/implementation_6.25mhz/timing_summary.rpt), [Setup](logs/implementation_6.25mhz/setup_paths.rpt), [Hold](logs/implementation_6.25mhz/hold_paths.rpt) |
| Routing | [Status](logs/implementation_6.25mhz/route_status.rpt) |
| Pin mapping and clocks | [IO](logs/implementation_6.25mhz/io.rpt), [Clocking Wizard](logs/implementation_6.25mhz/clock_wizard.rpt), [Clocks](logs/implementation_6.25mhz/clocks.rpt) |
| Signoff checks | [DRC](logs/implementation_6.25mhz/drc.rpt), [Methodology](logs/implementation_6.25mhz/methodology.rpt), [Timing check](logs/implementation_6.25mhz/check_timing.rpt), [CDC](logs/implementation_6.25mhz/cdc.rpt) |
| Bitgen gate | [Result](logs/implementation_6.25mhz/implementation_result.txt) |

## Remaining verification

The functional regression, board RTL simulations and final physical implementation passed. Subsequent physical board verification on 2026-12-20 completed with successful JTAG programming, matching configuration readback, and user-confirmed PASS and BTN0 restart LED behavior. The [Lab 01 board validation record](board_validation.md) documents the successful programming, configuration readback and user-confirmed reset test. The official RISC-V architectural test suite has not been executed. The project-specific self-checking regression covers all 48 instruction mnemonics and architectural scenarios using the independent oracle.
