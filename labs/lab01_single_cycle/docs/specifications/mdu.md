# Multiply/Divide Unit（乘除法单元，MDU）

## Scope

The independent combinational RV32M MDU implements all eight integer multiplication and division instructions from RV32IM Single-Cycle Architecture v0.1. It uses 32-bit operands and returns a 32-bit result. The RV32I ALU and currently verified RV32I Core retain their interfaces; the future Decoder will select the MDU using exec_sel after validating the RV32M opcode and funct7.

Instruction semantics follow the [RISC-V M extension](https://docs.riscv.org/reference/isa/unpriv/m-st-ext.html) and [RV32/64G instruction listings](https://docs.riscv.org/reference/isa/unpriv/rv-32-64g.html).

## Interface

Module: `rtl/cores/rv32/single_cycle/core/mdu.sv`.

| Name | Direction / type | Meaning |
|---|---|---|
| a | Input [31:0] | First register operand, rs1_data |
| b | Input [31:0] | Second register operand, rs2_data |
| mdu_op | Input [2:0] | RV32M funct3 control |
| mdu_result | Output [31:0] | Selected combinational result |

There is no clock, reset, handshake or state register. The numeric encoding is defined in `rtl/common/packages/mdu_op_pkg.sv` and corresponds directly to funct3 for valid OP (0110011) instructions with funct7=0000001.

| Symbol | funct3 | Interpretation | Result |
|---|---|---|---|
| MDU_MUL | 000 | Low product, signedness independent | Product[31:0] |
| MDU_MULH | 001 | Signed × signed | Product[63:32] |
| MDU_MULHSU | 010 | Signed first operand × unsigned second operand | Product[63:32] |
| MDU_MULHU | 011 | Unsigned × unsigned | Product[63:32] |
| MDU_DIV | 100 | Signed division | Quotient truncated toward zero |
| MDU_DIVU | 101 | Unsigned division | Quotient |
| MDU_REM | 110 | Signed remainder | Remainder with the dividend's sign |
| MDU_REMU | 111 | Unsigned remainder | Remainder |

All eight binary control values are valid. A control containing X or Z selects zero in four-state simulation.

## Shared multiplication datapath

The four multiply operations select the sign-extension bits of two 33-bit signed operands. MULH extends both sign bits; MULHSU extends the sign bit of a and zero-extends b; MUL and MULHU zero-extend both. The additional bit ensures that unsigned input values above 0x7FFFFFFF are interpreted correctly. A single signed multiplication generates the 66-bit intermediate product, and the result mux selects its low 32 bits or bits [63:32]. The low 32 bits of any signed interpretation are identical modulo 2^32.

The single RTL multiplication expression permits DSP inference and avoids separate arithmetic expressions for every signedness combination. The physical DSP and LUT mapping is measured using Vivado.

## Shared quotient and remainder datapath

DIV and REM select signed operand interpretation. Negative operands are converted to unsigned two's-complement magnitudes, including the magnitude 0x80000000 for the most-negative signed integer. DIVU and REMU directly use the unsigned operands.

One restoring divider is expanded into 32 combinational stages. Starting with remainder zero, stage k consumes the k-th dividend bit and uses a k-bit shifted remainder. The remainder cannot exceed the prefix of the dividend consumed so far, so the subtractor needs only k+1 bits, including its underflow bit. A nonzero divisor bit above the current k-bit prefix also prevents subtraction. The stage emits one quotient bit and selects the shifted remainder or difference. For a nonzero divisor each resulting remainder is smaller than the divisor. The stages produce all quotient bits and the final remainder simultaneously. Both signed and unsigned divide/remainder instructions share the same subtract-and-select chain.

Quotient sign is restored from the XOR of the signed input signs. Remainder sign is restored from the dividend's sign. This produces truncation toward zero for signed division. Division and remainder are selected only at the final result mux; the RTL uses one shared chain without a separate quotient or remainder arithmetic operator.

```mermaid
flowchart LR
    A["a / b"] --> EXT["Selected 33-bit sign extension"]
    OP["mdu_op"] --> EXT
    EXT --> MUL["Shared signed multiplication"]
    A --> MAG["Unsigned magnitudes"]
    OP --> MAG
    MAG --> DIV["32 combinational divide stages"]
    DIV --> Q["Quotient magnitude"]
    DIV --> R["Remainder magnitude"]
    Q --> SIGN["Sign restore / special cases"]
    R --> SIGN
    A --> SIGN
    MUL --> MUX["Result selection"]
    SIGN --> MUX
    OP --> MUX
    MUX --> OUT["mdu_result"]
```

## Special cases

| Condition | DIV | DIVU | REM | REMU |
|---|---|---|---|---|
| b = 0 | FFFFFFFF | FFFFFFFF | a | a |
| a = 80000000, b = FFFFFFFF | 80000000 | 00000000 | 00000000 | 80000000 |

Signed overflow is the one pair INT_MIN / -1. The output mux explicitly handles overflow and division by zero as defined by RV32M. These arithmetic conditions return defined results and do not generate architectural fault requests.

For example, the bit representation of -7 / 3 yields DIV=0xFFFFFFFE and REM=0xFFFFFFFF. With a=0xFFFFFFFF and b=0xFFFFFFFF, MULH=0x00000000, MULHSU=0xFFFFFFFF and MULHU=0xFFFFFFFE.

## Verification and synthesis

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_mdu_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_mdu_xsim.sh
bash scripts/synthesis/single_cycle/run_mdu_synth.sh
bash scripts/synthesis/single_cycle/run_mdu_synth.sh 125
```

Compile mdu_op_pkg.sv, then mdu.sv and mdu_tb.sv. The testbench includes explicit expected results, the complete 16 × 16 boundary operand matrix in all eight modes, and 512 deterministic random operand pairs per mode. The independent SV reference uses 64-bit signed/unsigned arithmetic and quotient/remainder operators. Random generation includes uniform pairs, small signed divisors, power-of-two divisors and small signed dividends. Unknown controls and recovery are also checked.

The default standalone XC7Z020 synthesis uses a 20 ns input-to-output max-delay budget as a reference to the verified RV32I system's 50 MHz synthesis target. Supplying a positive period in nanoseconds generates the corresponding max-delay constraint before synthesis and saves its reports in a separate experiment directory. A 125 ns budget corresponds to an 8 MHz reference cycle. The MDU is combinational, so these are path budgets. Mode-specific path reports are generated from the same synthesized netlist using case analysis of funct3. The cell report retains actual DSP and carry-cell names, and synthesis RTL component statistics and the generated netlist support the shared hardware analysis.

See the [actual verification record](../experiments/mdu/verification.md). Integrating MDU into the Core, enabling RV32M decode, and timing the complete RV32IM system are later integration work.
