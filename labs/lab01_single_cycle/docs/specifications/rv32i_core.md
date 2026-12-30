# RV32I Core Integration（RV32I 单周期整核）

## Scope

The current integrated RV32I system implements the 40 base instruction mnemonics within RV32IM Single-Cycle Architecture v0.1. Thirty-eight instructions can commit normally, including FENCE. ECALL and EBREAK use the independent system-stop requests specified by the decoder and halt the Core at the issuing PC. RV32M, CSR and privileged encodings remain unsupported at this milestone.

The system instantiates independent `rv32i_core`, `instruction_memory` and `data_memory` modules. See the [implemented architecture](../architecture/rv32i_core_integration.md) and the [original v0.1 architecture diagram](../architecture/RV32IM_Architecture_v0.1.drawio).

## Core interface

Module: `rtl/cores/rv32/single_cycle/core/rv32i_core.sv`.

| Name | Direction / type | Meaning |
|---|---|---|
| RESET_VECTOR | Parameter [31:0] | Reset PC, default 0x00000000 |
| clk | Input | Shared rising-edge clock |
| rst | Input | Active-high synchronous reset |
| imem_addr | Output [31:0] | Current PC, byte address |
| imem_rdata | Input [31:0] | Asynchronous fetched instruction |
| imem_access_fault | Input | Current instruction-memory alignment/range fault |
| dmem_addr | Output [31:0] | Effective byte address |
| dmem_ren | Output | Qualified read enable |
| dmem_wen | Output | Qualified write enable |
| dmem_wdata | Output [31:0] | Lane-aligned store data |
| dmem_wstrb | Output [3:0] | LSU byte write strobes |
| dmem_rdata | Input [31:0] | Asynchronous containing word |
| dmem_access_fault | Input | Current data-memory range fault, independent of enables |
| halted | Output | Sticky stop or fault status |
| fault | Output | Sticky architectural fault flag |
| stop_reason | Output [3:0] | Latched reason defined in core_status_pkg |
| debug_pc | Output [31:0] | Current PC |
| commit_valid | Output | Registered successful instruction indication |
| commit_pc | Output [31:0] | Issuing PC of last successful instruction |
| commit_instr | Output [31:0] | Instruction word of last successful instruction |
| commit_next_pc | Output [31:0] | Selected next PC of last successful instruction |
| commit_reg_write | Output | Actual architectural register write of last successful instruction |
| commit_rd | Output [4:0] | Destination index on a successful write, otherwise zero |
| commit_wdata | Output [31:0] | Actual write-back data on a successful write, otherwise zero |

The independent Core does not contain local memory arrays. The system wrapper in `rtl/cores/rv32/single_cycle/top/rv32i_system_top.sv` exposes clk, rst, halted, fault, stop_reason, debug_pc and the complete commit trace. Its parameters are RESET_VECTOR, IMEM_DEPTH_WORDS=256, IMEM_BASE_ADDR=0, IMEM_INIT_FILE="", DMEM_DEPTH_WORDS=256 and DMEM_BASE_ADDR=0. The verification and populated-ROM synthesis use DMEM_BASE_ADDR=0x1000, consistent with the v0.1 bare-metal profile. IMEM and PC reset default to zero.

## Datapath

The full Core directly reuses program_counter and next_pc_logic with a single shared pc_plus4 = pc + 4. The earlier instruction_fetch wrapper is retained as its independent sequential-fetch validation target. Existing instruction_decoder, register_file, immediate_generator, alu, branch_unit and load_store_unit instances preserve their interfaces.

| Mux | Existing control | Value |
|---|---|---|
| ALU operand A | ALU_SRC_A_RS1 | rs1_data |
| | ALU_SRC_A_PC | pc |
| | ALU_SRC_A_ZERO | 0 |
| ALU operand B | ALU_SRC_B_RS2 | rs2_data |
| | ALU_SRC_B_IMM | imm |
| Write-back | WB_EXEC | alu_result |
| | WB_LOAD | load_result |
| | WB_PC_PLUS4 | pc_plus4 |

The integer ALU is the RV32I execute-result source. Branch comparison and next-PC selection use the existing Decoder encodings. JALR's selected target has bit 0 cleared by next_pc_logic. LSU uses the ALU effective address and raw decoded memory requests.

## Fault and stop priority

The 4-bit reason constants in core_status_pkg define an explicit deterministic priority, highest first. Faults precede system stops. Current fetch errors precede decoding the fetched word, and alignment faults precede memory range faults on a decoded access.

| Priority | Code | Symbol | Condition |
|---:|---:|---|---|
| 1 | 1 | STOP_PC_MISALIGN | Current PC low two bits are nonzero |
| 2 | 2 | STOP_IMEM_ACCESS | IMEM access fault |
| 3 | 3 | STOP_ILLEGAL | Decoder reports illegal or unsupported instruction |
| 4 | 4 | STOP_TARGET_MISALIGN | Actual branch or jump target is misaligned |
| 5 | 5 | STOP_LOAD_MISALIGN | mem_read && misalign |
| 6 | 6 | STOP_STORE_MISALIGN | mem_write && misalign |
| 7 | 7 | STOP_LOAD_ACCESS | mem_read && dmem_access_fault |
| 8 | 8 | STOP_STORE_ACCESS | mem_write && dmem_access_fault |
| 9 | 9 | STOP_ECALL | ECALL request |
| 10 | 10 | STOP_EBREAK | EBREAK request |
| — | 0 | STOP_NONE | Successful instruction or reset status |

An aligned jump target outside IMEM commits the jump (including its link if enabled), then faults when that address is fetched. A non-taken branch selects PC+4; its unused target alignment is irrelevant. DMEM faults on non-memory instructions do not cause a stop. Data accesses are naturally aligned and entirely contained within the configured word region when the alignment and DMEM range checks both pass.

## Execution guard and architectural state

```text
execute_en = !rst && !halted && !fault_now && !stop_now
pc_en      = execute_en
rf_we      = execute_en && reg_write && (rd != 0)
dmem_ren   = execute_en && mem_read
dmem_wen   = execute_en && mem_write
```

Fault and stop detection uses current PC, fetched instruction decode, actual jump target, LSU alignment and independent memory address faults. The raw decoded memory requests qualify data faults. DMEM read data is consumed only by the LSU and write-back path, so the guard has no feedback from qualified memory enables or read data.

At the rising clock edge:

- With rst asserted, the PC returns to RESET_VECTOR, status and the entire commit trace are cleared. RF and DMEM storage retain their contents.
- With execute_en asserted, PC advances, qualified RF/DMEM writes take effect, and the successful instruction trace is captured with commit_valid=1.
- On the first fault or system stop, PC and RF/DMEM hold. halted becomes one, fault records whether the reason is a fault, and stop_reason captures the winning reason. commit_valid becomes zero.
- While halted, status and PC hold until synchronous reset, all qualified memory/write requests are zero, and commit_valid is zero. When commit_valid is zero the payload retains the previous committed trace until reset. Consumers must qualify payload fields with commit_valid.

The architecture retains unspecified power-up values for ordinary RF and DMEM storage, so test programs initialize every operand and loaded byte before use. x0 reads as zero and register writes with rd=0 are blocked. ECALL/EBREAK do not commit, and no architectural trap or CSR state is present.

## Verification and synthesis

Run from the repository root:

```bash
bash scripts/simulation/single_cycle/run_rv32i_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_rv32i_xsim.sh
bash scripts/regression/single_cycle/run_rv32i_regression.sh
bash scripts/synthesis/single_cycle/run_rv32i_synth.sh
bash scripts/synthesis/single_cycle/run_rv32i_synth.sh 20
```

The checked-in assembly plus word image and independent Python reference trace are in `software/tests/single_cycle/`. With the RISC-V GNU assembler/linker/objcopy and Python installed, regenerate the image and fixture using `bash software/tools/single_cycle/build_rv32i_core_test.sh`.

The self-checking system testbench covers all 40 base instruction mnemonics, execution flow, loop and function calls, load/store behavior, fault/stop priority, sticky halt, reset and write/commit suppression. It checks actual state before and after each edge, comparing every physical RF entry and DMEM word for correct changes or preservation. The reference program trace is independently generated from instruction encodings and verified against the DUT. The previous module regression runs in a separate build directory, preserving their saved historical results.

The populated-ROM system synthesis targets xc7z020clg400-1. The no-argument run reproduces the original unconstrained synthesis and 10 ns post-synthesis analysis. Supplying a positive clock period in nanoseconds applies the specified clock constraint before synthesis and saves its reports in a separate experiment directory. A period of 20 ns corresponds to 50 MHz. Actual operating frequency requires timing verification after placement and routing. See the [actual verification record](../experiments/rv32i_core/verification.md).
