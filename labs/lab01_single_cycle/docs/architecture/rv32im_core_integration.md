# RV32IM Single-Cycle Core — Implemented Architecture v0.1

The integrated RV32IM system implements the RV32I base and all eight RV32M arithmetic instructions using independent Core, IMEM and DMEM instances. The [RV32I baseline implementation](rv32i_core_integration.md) and the [original v0.1 architecture](RV32IM_Architecture_v0.1.drawio) are retained.

## Actual datapath

```mermaid
flowchart LR
    subgraph SYS["rv32im_system_top"]
        subgraph CORE["rv32im_core"]
            PC["program_counter"] -->|pc| P4["PC + 4"]
            PC -->|pc| NPC["next_pc_logic"]
            P4 -->|pc_plus4| NPC
            NPC -->|next_pc| PC
            DEC["rv32im_instruction_decoder"] -->|rs1 / rs2 / rd| RF["register_file"]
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
            RF -->|rs1_data / rs2_data| MDU["mdu"]
            DEC -->|mdu_op| MDU
            ALU -->|alu_result| EX["Execution Result MUX"]
            MDU -->|mdu_result| EX
            DEC -->|exec_sel| EX
            EX -->|exec_result| WB["Write-back MUX"]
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

The RV32IM decoder extends the existing RV32I decoder with OP / funct7=0000001 recognition. Both ALU and MDU are combinational. The MDU receives the two raw register read values and its result is selected by exec_sel. The effective address and JALR target continue to use the raw ALU result. One PC+4 adder supplies sequential next PC and link write-back.

Each enabled instruction completes on a single rising edge. The same guard qualifies PC, RF and DMEM updates, and the registered trace records the selected write-back value. ECALL, EBREAK and faults stop the Core with sticky status until synchronous reset. Division by zero and signed division overflow produce the MDU architectural results and commit normally.

The full system with the populated 256-word IMEM and 256-word DMEM was synthesized for xc7z020clg400-1 with a 125 ns (8 MHz) clock constraint. The critical data path estimate is 112.349 ns, through the combinational division chain to RF write-back. See the [PYNQ-Z2 FPGA implementation](pynq_z2_implementation.md) for the board wrapper, generated-clock implementation and board verification procedure.

[Core interface and control specification](../specifications/rv32im_core.md) · [Verification and synthesis results](../experiments/rv32im_core/verification.md)
