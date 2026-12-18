# RV32I Single-Cycle Core — Implemented Architecture v0.1

The implemented RV32I subsystem connects the independent rv32i_core, instruction_memory and data_memory instances through the existing Harvard interfaces. This diagram describes the implemented system at the current integration milestone. The original [RV32IM v0.1 architecture](RV32IM_Architecture_v0.1.drawio) continues to describe the complete planned RV32IM data path, including the later MDU.

![Implemented RV32I core integration](RV32I_Core_Integration_v0.1.png)

## Actual datapath

```mermaid
flowchart LR
    subgraph SYS["rv32i_system_top"]
        subgraph CORE["rv32i_core"]
            PC["program_counter"] -->|pc| P4["PC + 4"]
            PC -->|pc| NPC["next_pc_logic"]
            P4 -->|pc_plus4| NPC
            NPC -->|next_pc| PC
            DEC["instruction_decoder"] -->|rs1 / rs2 / rd| RF["register_file"]
            DEC -->|imm_sel| IMM["immediate_generator"]
            RF -->|rs1_data| A["Operand A MUX"]
            PC -->|pc| A
            RF -->|rs2_data| B["Operand B MUX"]
            IMM -->|imm| B
            A --> ALU["alu"]
            B --> ALU
            DEC -->|alu_op| ALU
            DEC -->|alu_src_a| A
            DEC -->|alu_src_b| B
            RF --> BR["branch_unit"]
            DEC -->|branch_en / funct3| BR
            BR -->|branch_taken| NPC
            IMM -->|imm| NPC
            ALU -->|alu_result| NPC
            DEC -->|next_pc_sel| NPC
            ALU -->|alu_result| LSU["load_store_unit"]
            RF -->|rs2_data| LSU
            DEC -->|mem_read / mem_write / funct3| LSU
            ALU --> WB["Write-back MUX"]
            LSU -->|load_result| WB
            P4 -->|pc_plus4| WB
            DEC -->|wb_sel| WB
            WB -->|wb_data| RF
            PC -->|pc alignment| GUARD
            DEC -->|raw requests / illegal / ECALL / EBREAK| GUARD["Fault / execution guard"]
            NPC -->|target_misaligned| GUARD
            LSU -->|misalign| GUARD
            GUARD -->|pc_en| PC
            GUARD -->|rf_we| RF
            GUARD --> STAT["Registered halt/fault/reason & commit trace"]
            WB --> STAT
            PC --> STAT
            NPC --> STAT
        end
        IMEM["instruction_memory"]
        DMEM["data_memory"]
        PC -->|imem_addr| IMEM
        IMEM -->|imem_rdata| DEC
        IMEM -->|imem_rdata| IMM
        IMEM -->|imem_rdata| STAT
        IMEM -->|imem_access_fault| GUARD
        LSU -->|dmem_addr / wdata / wstrb| DMEM
        DMEM -->|dmem_rdata| LSU
        DMEM -->|dmem_access_fault| GUARD
        GUARD -->|dmem_ren / dmem_wen| DMEM
    end
```

The previously verified instruction_fetch and instruction_fetch_top provide the sequential fetch subset and retain their existing interfaces. The full Core uses program_counter and next_pc_logic directly with a single PC+4 adder that also supplies jump write-back.

The LSU, decoder and memory access checks feed the same execution guard. The guard observes address, instruction control and range information independently of the final memory enables. A single rising edge updates PC, RF, DMEM and the registered trace for an eligible instruction. Faults and ECALL/EBREAK stop requests preserve PC and suppress architectural writes; status is sticky until synchronous reset. Reset sets PC and clears status/trace while retaining memory and register storage.

The current execute-result source is the integer ALU. The future RV32M integration will extend this section through the v0.1 execute-result mux.

[Core interface specification](../specifications/rv32i_core.md) · [Actual system verification](../experiments/rv32i_core/verification.md)
