# Data Memory（数据存储器，DMEM）

## Scope

Independent byte-addressed 32-bit data memory for RV32IM Single-Cycle Architecture v0.1, targeting PYNQ-Z2 (XC7Z020). The default capacity is 256 × 32 bits (1 KiB). Reads are combinational and writes occur at the rising edge of clk, with four independent byte write strobes. The layout is little-endian.

The v0.1 [system architecture](../architecture/RV32IM_System_Architecture_v0.1.png) defines the separate Core and DMEM ports. The future LSU supplies the byte address, lane-aligned write data and strobes, and extracts or extends bytes and halfwords from the returned word. The external execution guard supplies the qualified read/write enables.

## Parameters and interface

Module: `rtl/cores/rv32/single_cycle/memory/data_memory.sv`.

| Name | Direction / type | Default or meaning |
|---|---|---|
| DEPTH_WORDS | Parameter, integer | 256, positive word count, including non-power-of-two depths |
| BASE_ADDR | Parameter, logic [31:0] | 0x00000000, four-byte-aligned base byte address |
| clk | Input | Rising-edge write clock |
| dmem_addr | Input [31:0] | Effective byte address from the LSU |
| dmem_ren | Input | Qualified read enable |
| dmem_wen | Input | Qualified write enable |
| dmem_wdata | Input [31:0] | Lane-aligned data supplied by the LSU |
| dmem_wstrb | Input [3:0] | Byte lane write enables |
| dmem_rdata | Output [31:0] | Full containing word on a legal enabled read, otherwise zero |
| dmem_access_fault | Output | Address outside the configured range |

The parameterized region occupies precisely 4 × DEPTH_WORDS bytes. The end-exclusive address may equal 2^32 and must not exceed it. Static simulation checks reject non-positive depth, unaligned BASE_ADDR and address-space wrap. The four-byte-aligned base keeps lane selection consistent with architectural address bits [1:0]. The default zero base is the v0.1 isolated-memory test profile. BASE_ADDR=0x00001000 supports the planned bare-metal profile.

## Address mapping and range checking

```text
byte_offset = dmem_addr - BASE_ADDR
word_offset = byte_offset >> 2
address_valid = (dmem_addr >= BASE_ADDR) && (word_offset < DEPTH_WORDS)
```

All offsets in the RTL comparison are full-width unsigned 32-bit values. The truncated word index is used only for legal reads and writes. With default parameters, the legal byte address range is 0x00000000–0x000003FF, and the word index is address[9:2]. For example, 0x00000400 must assert the access fault even though its low index bits are the same as address zero.

All four byte addresses belonging to a word select the same 32-bit storage location. Access size, byte selection and alignment checking belong to the LSU. A legal address such as 0x000003FF selects the final word; architectural validation of a halfword or word access at that address is external to DMEM.

dmem_access_fault is combinational and independent of dmem_ren, dmem_wen, dmem_wstrb and clock. This supports the v0.1 execution guard, which observes address faults before enabling valid architectural requests, without introducing a request/fault dependency loop. Invalid addresses return zero and suppress all writes. Unknown address validity selects the safe fault and read defaults in four-state simulation.

| Address valid | dmem_ren | dmem_access_fault | dmem_rdata |
|---:|---:|---:|---|
| 0 | Any | 1 | 0 |
| 1 | 0 | 0 | 0 |
| 1 | 1 | 0 | Containing word |

## Little-endian byte strobes

For byte base A of a stored word, byte lane 0 corresponds to A and lane 3 corresponds to A+3.

| Strobe bit | Address in word | Data bits |
|---:|---|---|
| 0 | A+0 | [7:0] |
| 1 | A+1 | [15:8] |
| 2 | A+2 | [23:16] |
| 3 | A+3 | [31:24] |

On a rising edge of clk, a legal address with dmem_wen=1 updates each asserted lane from the same lane of dmem_wdata. Other lanes retain their previous contents. All sixteen strobe patterns are accepted, including zero (no update) and noncontiguous masks. The low address bits identify the architectural lane for the LSU; the mask supplied to DMEM directly controls which bytes change.

Example starting with stored word 0x44332211:

| Write | strobe | dmem_wdata | Result word |
|---|---|---|---|
| Byte at A+1 | 0010 | 0x0000AA00 | 0x4433AA11 |
| Low halfword | 0011 | 0x0000CAFE | 0x4433CAFE |
| High halfword | 1100 | 0xBABA0000 | 0xBABA2211 |
| Word | 1111 | 0x12345678 | 0x12345678 |

Each row independently begins from the stated starting word.

## Timing and initialization

An enabled legal read returns the currently stored word through combinational logic. When read and write are enabled at the same address, the read observes the old value before the rising edge and the updated value after the write and combinational propagation. Changes to write inputs between rising edges leave the stored data intact. The module has no reset port or memory initialization, so ordinary bytes have unspecified initial values until explicitly written. During reset or faults the external execution guard suppresses dmem_wen.

The RTL uses a single word array with per-byte synchronous writes and an asynchronous read. This permits distributed RAM inference on XC7Z020. The actual physical mapping is determined by Vivado synthesis; dedicated synchronous-read BRAM would require a different access timing contract. The memory uses inferred RTL with no forced primitive or RAM style.

## Verification

From the repository root:

```bash
bash scripts/simulation/single_cycle/run_dmem_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_dmem_xsim.sh
bash scripts/synthesis/single_cycle/run_dmem_synth.sh
```

The self-checking testbench uses a byte-oriented reference across four configurations: default 256 words, relocated three words, one word ending at the 32-bit address-space limit, and a high-base five-word memory. It initializes through the actual write interface, scans every byte address, covers all sixteen strobe masks, word/halfword/byte writes, disabled reads and writes, read-before-write timing, full-range and wrap checks with every enable combination, and final full-word readback. Icarus also checks four invalid parameter configurations.

Independent synthesis targets xc7z020clg400-1 with default parameters. See the [actual verification record](../experiments/data_memory/verification.md).
