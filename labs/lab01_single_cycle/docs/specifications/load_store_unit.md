# Load/Store Unit（访存单元，LSU）

## Scope

The combinational LSU implements RV32I LB, LH, LW, LBU, LHU, SB, SH and SW for RV32IM Single-Cycle Architecture v0.1. It receives the effective byte address from the existing ALU, maps the low register bytes into the addressed little-endian write lanes, and extracts and extends load data from the existing Data Memory. The external fault and execution guard qualifies the final memory and register write requests.

## Interface

Module: `rtl/common/lsu/load_store_unit.sv`.

| Name | Direction / type | Meaning |
|---|---|---|
| alu_result | Input [31:0] | Effective byte address, computed by ALU as rs1_data + imm |
| rs2_data | Input [31:0] | Store source from Register File |
| funct3 | Input [2:0] | Raw access size and sign selection from instruction_decoder |
| mem_read | Input | Raw decoded load request |
| mem_write | Input | Raw decoded store request |
| dmem_rdata | Input [31:0] | Full containing word returned by data_memory |
| dmem_addr | Output [31:0] | Effective byte address forwarded directly to data_memory |
| dmem_wdata | Output [31:0] | Store data aligned to the addressed byte lanes |
| dmem_wstrb | Output [3:0] | Byte write strobes for a legal aligned decoded store |
| load_result | Output [31:0] | Extracted and extended load value for the write-back mux |
| misalign | Output | Active decoded access violates size alignment |

The existing ALU_ADD and IMM_I/IMM_S controls select the effective address calculation in the earlier modules. The LSU uses the Decoder's existing funct3 values directly.

| Instruction | mem_read | mem_write | funct3 | Size (bytes) | Result / store source |
|---|---:|---:|---|---:|---|
| LB | 1 | 0 | 000 | 1 | Sign-extended selected byte |
| LH | 1 | 0 | 001 | 2 | Sign-extended selected halfword |
| LW | 1 | 0 | 010 | 4 | Full word |
| LBU | 1 | 0 | 100 | 1 | Zero-extended selected byte |
| LHU | 1 | 0 | 101 | 2 | Zero-extended selected halfword |
| SB | 0 | 1 | 000 | 1 | rs2_data[7:0] |
| SH | 0 | 1 | 001 | 2 | rs2_data[15:0] |
| SW | 0 | 1 | 010 | 4 | rs2_data[31:0] |

Idle requests, simultaneous raw read/write requests and reserved funct3 combinations select zero data, strobes and misalign. The Decoder is responsible for instruction legality and produces mutually exclusive legal memory requests.

## Little-endian data mapping

dmem_addr is always alu_result, including non-memory and misaligned instructions. Data Memory returns one complete word. The address low two bits select the operand within that word.

| Address[1:0] | Byte load data bits | SB strobe | SB data bits |
|---|---|---|---|
| 00 | [7:0] | 0001 | [7:0] |
| 01 | [15:8] | 0010 | [15:8] |
| 10 | [23:16] | 0100 | [23:16] |
| 11 | [31:24] | 1000 | [31:24] |

| Address[1:0] | Halfword data bits | SH strobe |
|---|---|---|
| 00 | [15:0] | 0011 |
| 10 | [31:16] | 1100 |

SW uses strobe 1111 for an aligned address. Unselected store data lanes are zero-filled. On a load, store data and strobes are zero. On a store, load_result is zero. Signed byte and halfword loads replicate the selected sign bit to the high result bits, while unsigned loads fill those bits with zeros.

For example, when dmem_rdata is 0x80FF7F00 and address[1:0]=11, LB returns 0xFFFFFF80 and LBU returns 0x00000080. When rs2_data is 0x12345678, SB at offset 3 produces dmem_wdata=0x78000000 and dmem_wstrb=1000.

## Alignment and external request gating

| Access size | Legal address low bits | Misalignment equation |
|---|---|---|
| Byte | All | 0 |
| Halfword | 00, 10 | alu_result[0] |
| Word | 00 | OR of alu_result[1:0] |

misalign depends only on alu_result, funct3 and the two **raw** Decoder requests. Misaligned stores produce both dmem_wdata=0 and dmem_wstrb=0000. Misaligned loads produce load_result=0. Valid aligned stores can generate strobes even while an external execution guard blocks the final write. The DMEM range check remains independent of the enables.

The following are the memory-related equations for the v0.1 full-core guard (including other fault and stop sources at integration):

```text
memory_fault = (mem_read || mem_write) && (misalign || dmem_access_fault)
execute_en = !rst && !halted && !fault_now && !stop_now
dmem_ren = execute_en && mem_read
dmem_wen = execute_en && mem_write
```

The LSU has no clock or reset and uses pure combinational processes. It observes neither the final qualified read/write enables nor dmem_access_fault. The guard qualifies the register write request separately, preventing an invalid load from updating its destination. Address range validation belongs to DMEM, with illegal instruction detection remaining at the Decoder.

```mermaid
flowchart LR
    DEC[instruction_decoder] -->|funct3 / mem_read / mem_write| LSU[load_store_unit]
    DEC -->|imm_sel| IMM[immediate_generator]
    IMM --> ALU[ALU]
    RF[Register File] --> ALU
    RF -->|rs2_data| LSU
    ALU -->|alu_result| LSU
    LSU -->|dmem_addr / wdata / wstrb| DMEM[data_memory]
    DMEM -->|dmem_rdata| LSU
    LSU -->|load_result| WB[Write-back mux]
    LSU -->|misalign| GUARD[Fault / execution guard]
    DMEM -->|dmem_access_fault| GUARD
    DEC -->|raw requests / illegal_instr| GUARD
    GUARD -->|dmem_ren / dmem_wen| DMEM
```

## Verification

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_lsu_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_lsu_xsim.sh
bash scripts/synthesis/single_cycle/run_lsu_synth.sh
```

The testbench exercises the independent LSU across all raw control combinations, funct3 values, byte lanes and six boundary-oriented data/address patterns. The integrated instance connects the existing instruction_decoder, immediate_generator, alu, LSU and relocated three-word data_memory, with the external memory-related execution guard equations. It verifies actual instruction encodings, positive and negative offsets, signed/unsigned extension, all byte and halfword lanes, read/write enable suppression, out-of-range and misaligned requests, ALU address wraparound and final memory readback. The full Core's sequential fault status and write-back commit remain integration work.

Independent synthesis targets xc7z020clg400-1. See [actual verification record](../experiments/load_store_unit/verification.md), [Data Memory specification](data_memory.md) and [Decoder specification](instruction_decoder.md).
