# RV32IM Core Integration（RV32IM 单周期整核）

## System and interface

The RV32IM extension implements the 40 RV32I base and eight RV32M instructions within the [implemented v0.1 architecture](../architecture/rv32im_core_integration.md). The existing RV32I core and top remain independently reproducible. The new [rv32im_core](../../../../rtl/cores/rv32/single_cycle/core/rv32im_core.sv) and [rv32im_system_top](../../../../rtl/cores/rv32/single_cycle/top/rv32im_system_top.sv) use the same complete external interfaces, parameter defaults, synchronous reset, Harvard memory connections and registered commit trace described in the [RV32I Core specification](rv32i_core.md). The integration instantiates the existing PC, RF, ImmGen, ALU, Branch Unit, Next-PC Logic, LSU and standalone MDU. IMEM and DMEM remain in the system top. The populated test and synthesis configuration uses 256 words each, IMEM base/reset PC zero and DMEM base 0x1000.

## Instruction decoder extension

The [RV32IM instruction decoder](../../../../rtl/common/decoder/rv32im_instruction_decoder.sv) wraps the validated [RV32I decoder](instruction_decoder.md), retaining the original fields and controls, including exec_sel from decode_ctrl_pkg. Its additional output mdu_op is three bits wide and uses [mdu_op_pkg](../../../../rtl/common/packages/mdu_op_pkg.sv). For an OP instruction (opcode 0110011) with funct7=0000001, the eight defined funct3 values select the following operations.

| Instruction | funct3 / mdu_op | exec_sel | wb_sel | reg_write | illegal_instr |
|---|---|---|---|---|---|---|
| MUL | 000 | EXEC_MDU | WB_EXEC | 1 | 0 |
| MULH | 001 | EXEC_MDU | WB_EXEC | 1 | 0 |
| MULHSU | 010 | EXEC_MDU | WB_EXEC | 1 | 0 |
| MULHU | 011 | EXEC_MDU | WB_EXEC | 1 | 0 |
| DIV | 100 | EXEC_MDU | WB_EXEC | 1 | 0 |
| DIVU | 101 | EXEC_MDU | WB_EXEC | 1 | 0 |
| REM | 110 | EXEC_MDU | WB_EXEC | 1 | 0 |
| REMU | 111 | EXEC_MDU | WB_EXEC | 1 | 0 |

All eight share the remaining controls below. The raw decode request permits rd=0; the execution guard suppresses the actual x0 write.

| Control | Value |
|---|---|
| alu_op | ALU_ADD (0) |
| imm_sel | IMM_NONE |
| alu_src_a | ALU_SRC_A_RS1 |
| alu_src_b | ALU_SRC_B_RS2 |
| next_pc_sel | NEXT_PC_SEQ |
| branch_en, mem_read, mem_write | 0 |
| ecall_req, ebreak_req | 0 |

For all other encodings, the full [RV32I control table](instruction_decoder_control_table.md) applies, with exec_sel=EXEC_ALU and mdu_op=MDU_MUL (000). Reserved opcode/funct3/funct7 combinations preserve the illegal-instruction indication and safe side-effect controls; an indeterminate M funct3 or funct7 does not enable M execution in four-state simulation. CSR and other extension instructions retain the baseline illegal-instruction behavior.

The [consolidated 48-instruction control table](rv32im_instruction_decoder_control_table.md) records the final decoder controls together.

## Execution and write-back

The MDU receives rs1_data and rs2_data directly and uses the existing [MDU arithmetic specification](mdu.md). The original operand multiplexers supply the independent ALU.

| Control | Selected value |
|---|---|
| EXEC_ALU (0) | alu_result |
| EXEC_MDU (1) | mdu_result |
| WB_EXEC (0) | exec_result |
| WB_LOAD (1) | load_result |
| WB_PC_PLUS4 (2) | pc_plus4 |

LSU effective address and next_pc_logic JALR address receive alu_result. The branch comparator receives both register operands. A single pc_plus4 signal supplies sequential next PC and link write-back. M instructions select the sequential next PC, have no memory operation and commit their result at the normal rising edge.

| Special case | Result |
|---|---|
| DIV or DIVU with divisor zero | FFFFFFFF |
| REM or REMU with divisor zero | Dividend |
| DIV with 80000000 / FFFFFFFF | 80000000 |
| REM with 80000000 % FFFFFFFF | 00000000 |

These are ordinary successful architectural operations under the M extension.

## State updates

The [existing fault priority and guard equations](rv32i_core.md#fault-and-stop-priority) are retained. Raw memory requests qualify LSU and DMEM faults independently of final enables. Reset suppresses execution and clears status/trace while retaining RF and DMEM storage. A successful instruction advances PC and captures its commit trace, with the selected execution result written when reg_write is set and rd is nonzero. A fault or system stop inhibits PC, RF and DMEM updates and clears commit_valid; halted, fault and stop_reason retain the first stop until reset. M arithmetic special cases generate no fault request.

## Verification and synthesis

Run the following from the repository root, after installing Icarus Verilog, the Vivado toolchain and, for regenerating the checked-in fixtures, the RISC-V GNU toolchain and Python.

```bash
bash software/tools/single_cycle/build_rv32im_core_test.sh
bash scripts/simulation/single_cycle/run_rv32im_decoder_tb.sh
bash scripts/simulation/single_cycle/run_rv32im_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_rv32im_decoder_xsim.sh
bash scripts/simulation/single_cycle/run_rv32im_xsim.sh
bash scripts/regression/single_cycle/run_rv32im_regression.sh
bash scripts/synthesis/single_cycle/run_rv32im_synth.sh 125 rv32i
bash scripts/synthesis/single_cycle/run_rv32im_synth.sh 125 rv32im
```

The decoder testbench retains the full baseline coverage and checks the eight M controls. The system testbench compares the independent program reference with the PC, register storage, memory, guard signals and trace before and after each clock edge. The synthesis scripts use the same instruction image and clock constraint for the two variants. Build artifacts reside in build/rv32im_core/. Selected original logs and reports are in the [actual verification record](../experiments/rv32im_core/verification.md). The 125 ns clock is a post-synthesis timing target for this populated image. Final operating frequency requires implementation timing.
