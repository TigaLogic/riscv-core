# Instruction Fetch（取指集成）

## v0.1 架构对应关系

本阶段实现 RV32IM Single-Cycle Architecture v0.1 中 Fetch & next PC 的顺序取指通路，以及取指访问故障的停止控制。

```mermaid
flowchart LR
    subgraph CORE["Core-side instruction_fetch"]
        PC["program_counter"]
        ADD["PC + 4"]
        GUARD["取指使能与故障门控"]
        HALT["halted 寄存器"]
        INSTR["instr / fetch_valid"]
        PC -->|pc| ADD
        ADD -->|next_pc| PC
        GUARD -->|pc_en| PC
        HALT --> GUARD
        GUARD --> INSTR
    end
    subgraph MEMORY["Independent IMEM"]
        ROM["instruction_memory"]
    end
    PC -->|imem_addr| ROM
    ROM -->|imem_rdata| INSTR
    ROM -->|imem_access_fault| GUARD
    ROM -->|imem_access_fault| HALT
```

- `instruction_fetch` 位于 rtl/cores/rv32/single_cycle/core/，包含已验证的 PC、组合 PC+4、取指有效门控和时钟上升沿锁存的 halted 状态。
- `instruction_fetch_top` 位于 rtl/cores/rv32/single_cycle/top/，将取指模块和独立 IMEM 并列实例化，通过 imem_addr、imem_rdata、imem_access_fault 连接。
- 当前 PC 驱动 IMEM 的字节地址接口。IMEM 在组合传播后返回指令和访问故障。
- 取指有效时，PC 在下一个时钟上升沿更新为 PC+4。故障立即阻断 PC 更新，并在上升沿锁存停止状态，复位清除该状态。
- v0.1 架构中的 Decoder、分支比较及 next-PC 选择已独立实现。完整 Core 已将共享 pc_plus4 接至 next_pc_logic 与写回选择器，选定的 next_pc 驱动同一独立 PC 寄存器。完整停止原因、故障门控和提交控制已在 [RV32I Core 集成](rv32i_core_integration.md) 中实现。详见 [下一 PC 控制及取指连接](../specifications/next_pc_logic.md#connection-to-instruction-fetch)。

原始 v0.1 [系统架构](RV32IM_System_Architecture_v0.1.png) 与 [单周期数据通路](RV32IM_Single_Cycle_Datapath_v0.1.png) 定义整体微架构。本文记录当前已实现的顺序取指子集。

[接口与行为规范](../specifications/instruction_fetch.md) · [实际集成验证](../experiments/instruction_fetch/verification.md)
