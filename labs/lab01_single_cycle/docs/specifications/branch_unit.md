# Branch Unit（分支比较单元）

## Scope

The RV32IM Single-Cycle Architecture v0.1 branch comparator evaluates the RV32I conditional branch instructions using register operands and the decoded enable. It is a 32-bit combinational module in `rtl/cores/rv32/single_cycle/core/branch_unit.sv`.

## Interface

| Name | Direction / type | Meaning |
|---|---|---|
| rs1_data | Input [31:0] | First Register File read operand |
| rs2_data | Input [31:0] | Second Register File read operand |
| funct3 | Input [2:0] | Branch condition from instruction_decoder |
| branch_en | Input | Legal branch request from instruction_decoder |
| branch_taken | Output | Qualified true condition |

The module uses the existing Decoder's raw funct3 and branch_en outputs. The internal cmp_true signal evaluates the condition, and branch_taken is branch_en && cmp_true.

| Instruction | funct3 | Condition |
|---|---|---|
| BEQ | 000 | rs1_data == rs2_data |
| BNE | 001 | rs1_data != rs2_data |
| BLT | 100 | Signed rs1_data < signed rs2_data |
| BGE | 101 | Signed rs1_data >= signed rs2_data |
| BLTU | 110 | Unsigned rs1_data < unsigned rs2_data |
| BGEU | 111 | Unsigned rs1_data >= unsigned rs2_data |
| Reserved | 010, 011 | False |

For example, 0x80000000 is less than 0x7FFFFFFF in signed order, but greater in unsigned order. Equality satisfies BGE and BGEU. When branch_en is zero, branch_taken is zero. Reserved and unknown funct3 values select a false condition. Unknown operand bits can propagate through a valid enabled comparison in four-state simulation.

The comparator has no architectural state. It feeds branch_taken to [next_pc_logic](next_pc_logic.md). The execution guard independently qualifies the final architectural state updates and handles illegal instructions.

## Verification

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_branch_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_branch_xsim.sh
bash scripts/synthesis/single_cycle/run_branch_synth.sh
```

The self-checking testbench covers all six conditions, reserved funct3, disabled comparisons, signed and unsigned boundary differences, the 8 × 8 operand matrix for every funct3 and enable value, unknown controls and recovery. Independent synthesis targets xc7z020clg400-1.

See the [actual verification record](../experiments/branch_unit/verification.md).
