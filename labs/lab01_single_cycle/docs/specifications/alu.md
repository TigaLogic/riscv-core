# Arithmetic Logic Unit（算术逻辑单元，ALU）

## Scope

Implement the integer ALU from RV32IM Single-Cycle Architecture v0.1. It receives two operands from the operand multiplexers and the operation selected by the decoder. The result feeds the execute-result multiplexer and the load/store address calculation. Multiplication and division belong to the separate MDU.

The arithmetic, comparison and shift semantics follow the [RV32I integer computational instructions](https://docs.riscv.org/reference/isa/v20260120/unpriv/rv32.html).

## Parameters and interface

Module: `rtl/common/alu/alu.sv`.

| Name | Direction / type | Meaning |
|---|---|---|
| XLEN | Parameter, positive integer | Operand and result width, default 32 |
| a | Input [XLEN-1:0] | Operand A |
| b | Input [XLEN-1:0] | Operand B |
| alu_op | Input [3:0] | Decoder-selected integer ALU operation |
| alu_result | Output [XLEN-1:0] | Combinational operation result |

The module is purely combinational. The v0.1 branch comparator and control logic determine branch conditions and architectural state updates separately.

## Shared decoder control encoding

The v0.1 architecture does not assign numeric ALU operation values. This implementation defines the following constants in `rtl/common/packages/alu_op_pkg.sv`. The low three bits match the corresponding RV32I funct3; bit 3 distinguishes SUB and SRA when selected by a fully validated instruction. The future decoder must import the shared package and select the appropriate operation after opcode and funct-field validation.

| Symbol | Encoding | Result |
|---|---|---|
| ALU_ADD | 4'h0 | a + b, low XLEN bits |
| ALU_SUB | 4'h8 | a − b, low XLEN bits |
| ALU_AND | 4'h7 | Bitwise a AND b |
| ALU_OR | 4'h6 | Bitwise a OR b |
| ALU_XOR | 4'h4 | Bitwise a XOR b |
| ALU_SLL | 4'h1 | Logical left shift |
| ALU_SRL | 4'h5 | Logical right shift |
| ALU_SRA | 4'hD | Sign-filling right shift |
| ALU_SLT | 4'h2 | Signed a < b, result 1 or 0 |
| ALU_SLTU | 4'h3 | Unsigned a < b, result 1 or 0 |
| Reserved | 4'h9, A, B, C, E, F | All-zero result |

An operation containing X or Z in RTL simulation uses the default all-zero result. Recognizing invalid instructions and qualifying register writes are the decoder and core's responsibilities.

## Arithmetic and shift semantics

ADD and SUB calculate modulo 2^XLEN. Signed overflow, unsigned carry and borrow discard any bits beyond XLEN, consistent with the RV32I result semantics. Signed SLT compares the two's-complement values directly, including opposite sign extrema; SLTU compares their unsigned magnitudes. The comparison result is zero-extended to XLEN bits.

The effective shift amount is the low ceil(log2(XLEN)) bits of b. At XLEN=32 this is b[4:0], and at XLEN=64 it is b[5:0]. SLL and SRL shift in zero bits; SRA replicates the original sign bit. For non-power-of-two widths, a selected shift amount greater than or equal to XLEN yields zeros for logical shifts or sign fill for an arithmetic right shift. At XLEN=1 the effective shift amount is zero.

The input type is an unsigned bit vector; signed operations use explicit signed interpretation. There are no conditional flag registers or overflow traps in this module. The architectural ALU uses XLEN=32; other widths are module-level parameter checks.

## Verification and synthesis

Run from the repository root:

```bash
bash scripts/simulation/single_cycle/run_alu_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_alu_xsim.sh
bash scripts/synthesis/single_cycle/run_alu_synth.sh
```

The scripts compile alu_op_pkg.sv before alu.sv and alu_tb.sv. The self-checking testbench drives four instances (XLEN 32, 64, 5 and 1) with common operands and compares each result. Its 1534 checks include 52 directed arithmetic/logic/comparison/shift cases, 192 shift-mask sweep cases, 128 deterministic random operand pairs per operation, and ten default-operation or recovery checks. The test uses explicit RV32 expected constants and a masked arithmetic reference model for the additional widths and random vectors.

Out-of-context synthesis targets the default XLEN=32 on xc7z020clg400-1. The architecture has no specified standalone timing constraints, so resource utilization and unconstrained input-to-output path reports characterize the combinational logic.

See the [verification record](../experiments/alu/verification.md) for actual results.
