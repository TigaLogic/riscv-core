# Register File（寄存器堆，RF）

## Scope

Implement the RV32IM Single-Cycle Architecture v0.1 integer register file with 32 architectural 32-bit registers (x0–x31), two independent combinational read ports and one rising-edge synchronous write port.

The module provides the register operands to the execution datapath and accepts write-back data. The v0.1 [single-cycle datapath](../architecture/RV32IM_Single_Cycle_Datapath_v0.1.png) defines the rs1, rs2, rd, rs1_data, rs2_data and wb_data connections.

## Interface

| Name | Direction / type | Meaning |
|---|---|---|
| clk | Input | Rising-edge write clock |
| reg_write | Input | Qualified register write enable |
| rs1 | Input [4:0] | First source register index |
| rs2 | Input [4:0] | Second source register index |
| rd | Input [4:0] | Destination register index |
| wb_data | Input [31:0] | Write-back data |
| rs1_data | Output [31:0] | Combinational value of register rs1 |
| rs2_data | Output [31:0] | Combinational value of register rs2 |

The five-bit indices are compatible with the RV32 instruction fields rs1 (instr[19:15]), rs2 (instr[24:20]) and rd (instr[11:7]). The future decoder supplies register indices and the control unit qualifies its write request. The module's reg_write input receives the externally gated `rf_we` from the architecture. The write-back mux supplies wb_data.

## Read and write semantics

- Both read ports continuously select their corresponding register. They may access the same or different indices independently of the write port.
- Reading index zero returns 0x00000000 at all times, including before any write.
- On each rising edge of clk, if reg_write is high and rd is nonzero, wb_data is stored at rd. All other architectural registers retain their values.
- A disabled write or a write to x0 has no effect.
- When a read address equals the write address, the read returns the old stored value before the rising edge and the newly stored value after the synchronous write and combinational propagation. No write-through bypass is used.
- Ordinary registers x1–x31 have unspecified power-up values until individually written. The register file has no reset port or initialization process. The core's qualified write enable suppresses writes during reset and faults.

## RTL and FPGA mapping

The implementation uses a single 32-entry, 32-bit SystemVerilog array with a synchronous conditional write process and two combinational read expressions. The write guard prevents writing index zero; the read expressions hardwire its architectural value to zero.

The asynchronous read ports and lack of bulk reset allow synthesis tools to infer distributed RAM. The RTL uses ordinary memory inference with no vendor memory primitive or forced RAM style. The physical mapping, including any duplicated storage needed for the independent read ports, is determined from the actual device synthesis report.

## Verification

Run from the repository root:

```bash
bash scripts/simulation/single_cycle/run_rf_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_rf_xsim.sh
bash scripts/synthesis/single_cycle/run_rf_synth.sh
```

The self-checking testbench initializes all 31 ordinary registers via the write port and covers all 1024 ordered pairs of read addresses. Directed checks exercise x0 writes, write-enable hold, independent read/write addresses, simultaneous reads of the destination, consecutive writes, high/low clock phases, falling-edge behavior and final readback. Each of the 1114 checks compares both read ports against the expected stored values.

Independent synthesis targets xc7z020clg400-1; the architecture does not specify a standalone clock period or I/O timing constraints. Inspect the actual LUT-as-memory, flip-flop and primitive usage in the utilization report.

See the [verification record](../experiments/register_file/verification.md) for actual results.
