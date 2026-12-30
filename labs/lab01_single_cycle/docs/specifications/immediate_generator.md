# Immediate Generator（立即数生成器，ImmGen）

## Scope

The immediate generator implements the ImmGen block in RV32IM Single-Cycle Architecture v0.1. It extracts a 32-bit immediate from a 32-bit instruction according to the format selected by the decoder. The bit layout and sign extension follow the [RV32I base instruction set, immediate encoding variants](https://docs.riscv.org/reference/isa/unpriv/rv32).

## Interface

Module: `rtl/common/immediate/immediate_generator.sv`.

| Name | Direction / type | Description |
|---|---|---|
| instr | Input [31:0] | Instruction word |
| imm_sel | Input [2:0] | Decoder-selected immediate format |
| imm | Output [31:0] | Assembled immediate value |

The output is combinational. There are no clock, reset, enable or state registers.

## Shared decoder control encoding

The v0.1 architecture names imm_sel without specifying its numerical encoding. This implementation establishes the following three-bit control encoding in `rtl/common/packages/imm_sel_pkg.sv`. The immediate generator and its testbench import the package; the future decoder must import the same constants.

| Symbol | Encoding | Selected immediate |
|---|---|---|
| IMM_NONE | 3'b000 | Zero |
| IMM_I | 3'b001 | I-type |
| IMM_S | 3'b010 | S-type |
| IMM_B | 3'b011 | B-type |
| IMM_U | 3'b100 | U-type |
| IMM_J | 3'b101 | J-type |
| Reserved | 3'b110, 3'b111 | Zero |

The case statement also returns zero for selectors containing unknown or high-impedance bits in RTL simulation. Valid selectors always interpret the instruction using the selected field layout; opcode and funct-field legality belong to the decoder.

## Immediate encoding

| Format | Assembled value before extension (high to low) | 32-bit output |
|---|---|---|
| I | instr[31:20] | Sign-extend the 12-bit immediate |
| S | instr[31:25], instr[11:7] | Sign-extend the 12-bit immediate |
| B | instr[31], instr[7], instr[30:25], instr[11:8], 0 | Sign-extend the 13-bit byte offset |
| U | instr[31:12], 12 zero bits | Use the 32-bit upper immediate |
| J | instr[31], instr[19:12], instr[20], instr[30:21], 0 | Sign-extend the 21-bit byte offset |

The concatenation-based RTL provides the signed I and S range −2048 through +2047, the even B range −4096 through +4094, and the even J range −1048576 through +1048574. U directly places the encoded 20 bits into imm[31:12] and clears imm[11:0]. B and J already represent byte offsets with imm[0] cleared; the external target adder adds them to the PC directly.

For RV32I shift-immediate encodings, IMM_I returns the complete 12-bit field, including the upper encoded function bits. The downstream decoder validates the function bits, and the shifter uses the low five bits as the shift amount. Branch and jump target alignment validation belongs to the downstream control logic.

## Verification

Run from the repository root:

```bash
bash scripts/simulation/single_cycle/run_immgen_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_immgen_xsim.sh
bash scripts/synthesis/single_cycle/run_immgen_synth.sh
```

Build scripts compile imm_sel_pkg.sv before immediate_generator.sv and immediate_generator_tb.sv. The self-checking testbench covers real instruction encodings, positive and negative extrema, B/J non-contiguous fields and the inserted low bit, both polarities of each encoded immediate bit, select changes with a fixed instruction, IMM_NONE, reserved selections, unknown selectors, and recovery after an undefined selection.

Out-of-context synthesis targets xc7z020clg400-1. Since the module is purely combinational and v0.1 has no specified standalone timing constraints, the report includes unconstrained input-to-output timing paths.

See the [verification record](../experiments/immediate_generator/verification.md) for actual simulation and synthesis evidence.
