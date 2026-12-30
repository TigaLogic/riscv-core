# Program Counter（程序计数器，PC）

## Scope

Implement the 32-bit PC register defined by RV32IM Single-Cycle Architecture v0.1. The PC is a byte address supplied to instruction memory. The next-PC logic outside this module selects the next address and provides the update enable.

## Parameters and interface

| Name | Direction / type | Meaning |
|---|---|---|
| RESET_VECTOR | Parameter, logic [31:0] | Reset address, default 0x00000000 |
| clk | Input | Rising-edge clock |
| rst | Input | Active-high synchronous reset |
| pc_en | Input | PC update enable |
| next_pc | Input [31:0] | Externally selected next instruction address |
| pc | Output [31:0] | Current registered instruction address |

## Sequential behavior

The module samples its inputs on the rising edge of clk. The following table defines the register's next state.

| rst | pc_en | PC after rising edge |
|---:|---:|---|
| 1 | 0 | RESET_VECTOR |
| 1 | 1 | RESET_VECTOR |
| 0 | 0 | Previous PC |
| 0 | 1 | next_pc |

Reset has priority over the enable. Asserting or deasserting rst between rising edges does not alter pc. Before the first reset or enabled rising edge, the register value is unspecified. The output represents the current register state.

PC+4, branch targets, JAL/JALR target selection, address alignment checks and fault gating belong to the external datapath and control logic. All 32 bits of next_pc are captured without modification when enabled, including addresses that the core would reject through its separate alignment checks.

## Implementation

The RTL is a single `always_ff @(posedge clk)` process with a synchronous reset branch followed by the update-enable branch. An omitted assignment when both inputs are low retains the previous register value. The reset vector is a compile-time parameter.

## Verification

Run from the repository root:

```bash
bash scripts/simulation/single_cycle/run_pc_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_pc_xsim.sh
bash scripts/synthesis/single_cycle/run_pc_synth.sh
```

The self-checking testbench uses two instances with RESET_VECTOR values 0x00000000 and 0x81234560. Its 33 checks cover reset priority, synchronous reset assertion away from a rising edge, disabled hold, consecutive and resumed updates, full-width external addresses, and the absence of falling-edge or transparent updates. Each check compares both instances.

The independent synthesis target is xc7z020clg400-1 with the default reset vector. The v0.1 architecture has no specified standalone PC clock period, so the timing report includes unconstrained paths.

See the [verification record](../experiments/program_counter/verification.md) for results and evidence.
