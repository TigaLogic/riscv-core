# rv32im_pipeline_core 五级流水架构规范（03.1–03.2）

单发射、顺序执行与退休，RV32 小端、IALIGN=32。沿用 Lab 02 默认复位 PC 0、IMEM 0 和 DMEM 0x10000，各 8192 字。PYNQ-Z2 xc7z020clg400-1 的当前目标周期为 20 ns（50 MHz），10 ns 留作全部功能完成后的优化目标。先验收 RV32I，再接入阻塞式 MDU。无预测、缓存、CSR 或中断。

## 数据通路

```text
IMEM → fetch → IF/ID → decode → ID/EX → execute → EX/MEM → memory → MEM/WB → writeback
          ↑                ↑                ↑                 ↕                 │
          └── EX redirect  └── WB bypass    └── EX/MEM, MEM/WB forwarding      │
                                                             DMEM       RF write + trace
```

在 rtl/cores/rv32/pipeline5/core 下按 fetch、decode、execute、memory、writeback、pipeline、control 划分。四个边界共用 pipeline_register，以 packed struct 的 $bits 设定 WIDTH。每个槽独立保存 valid。下表列出拟接入的载荷，后续阶段负责打包和消费。

| 边界 | 随指令传递的字段 |
|---|---|
| IF/ID | 请求 PC、指令、取指错误 |
| ID/EX | 以上字段、rs1/rs2 编号与使用位、读值、立即数、rd、ALU 操作及输入选择、分支类型、访存类型与 funct3、写回选择与使能、停止原因 |
| EX/MEM | PC、指令、实际 next_pc、rd 和写使能、ALU 或链接值、有效地址、前递后的 store 数据、访存控制、停止原因 |
| MEM/WB | PC、指令、next_pc、rd 和最终写值及使能、访存地址、写掩码和写数据、停止原因 |

## 握手与取消

- 上升沿采样。同步低有效复位或 flush 时立即屏蔽两个握手，沿上清空占用位。空槽或下游接受时可写入。满槽受阻时保持，出队同拍可替换，单独出队清空。无效载荷任意，副作用必须受 valid 限定。
- wb_ready 对应 writeback_stage.in_ready。正常指令 wb_fire = memwb_valid && wb_ready && !stop。故障令牌握手时锁存首故障并停止。仅 wb_fire 退休并递增 order，写 RF 还需 rd 非零且写使能。mem_fire = exmem_valid && mem_done && memwb_ready。ex_fire = ex_out_valid && exmem_ready。各级 out_ready 接实际消费条件，等待操作数时禁止消费 ID/EX。
- 两个独立端口分别使用 req_valid/ready 和 rsp_valid/ready，地址为字节地址，DMEM 另带 wstrb、wdata。请求受阻保持，接受后按序返回一次，最早次拍，响应受阻保持。复位同时取消两端事务。IF 用两项容量覆盖已接受未返回及缓存响应，预留返回空间，按请求 PC 排队。重定向清缓存，标记旧在途为丢弃，已展示的受阻请求保持到接受并丢弃其响应，目标请求随后发出。
- ID 同拍旁路 WB。EX 对两个源独立选择最新非零写者，覆盖分支和 store。EX/MEM 匹配 load 时阻塞，直到 MEM/WB 可提供数据。EX 等待期间锁存已前递值。例：周期 N 的 load 在 MEM，N+1 至 N+3 等待，N+3 接受响应并推进，N+4 消费者才可使用 WB 数据。
- MEM 每条访存保存请求已接受状态，store 在合法请求握手时按字节写一次，返回确认。受阻响应可由适配器保持。错误访问先检查范围与对齐，禁止错误写请求。EX 仅在 ex_fire 对已采用分支或跳转发一次 redirect，JALR 清 bit 0 后检查四字节对齐。清 IF/ID 和 ID/EX，分支本身进入 EX/MEM。
- 故障令牌按序推进，最老故障优先，取消更年轻指令并禁止其请求。非法、ECALL、EBREAK、地址错误在 WB 记录 PC、指令、原因并停止至复位，故障指令无正常退休。更老指令可排空。M 阶段仅允许一项 EX 请求，以握手记录发出和完成，后端独立推进。
- 验证按 wb_fire 对比 order、PC、指令、next_pc、rd 写事件和访存字段，并独立监测实际 RAM 写沿。断言检查保持、取消、x0、单次请求和顺序退休，复位及合法冲刷除外。

## 03.9 有效位与停止

[pipeline_control](../../../../rtl/cores/rv32/pipeline5/core/control/pipeline_control.sv) 将四个边界连接为弹性流水。stop 仅冲刷 IF/ID、ID/EX 和 EX/MEM，阻止 MEM/WB 新输入。保留 WB 当前令牌及独立的 commit_ready。空槽可吸收一项，id_hold、ex_hold 分别保留已有指令并屏蔽当前级消费。[逐拍示例与 RAM 写沿检查](../experiments/pipeline_control/verification.md)

## 03.10 源操作数前递

ID/EX 中的 resident 保存译码原值。[forwarding_unit](../../../../rtl/cores/rv32/pipeline5/core/control/forwarding_unit.sv) 按源独立选择最新有效非零写者，输出 operands 送 EX。EX/MEM 命中 load 时 load_wait 阻止指令消费，另一源仍可保存。对已解析的双源，局部 ex_hold 和下游背压期间均保持到 ex_fire。保存逻辑使用槽占用位，避免局部阻塞屏蔽 ex_valid 时丢失 WB 值。[逐拍示例与验证记录](../experiments/forwarding_unit/verification.md)

## 03.11 ID 级 load-use 冒险检测

[hazard_detection](../../../../rtl/cores/rv32/pipeline5/core/control/hazard_detection.sv) 检查 ID 的有效源与最近写者。ID/EX 中的匹配 load 或尚未正常移交 MEM/WB 的 EX/MEM 匹配 load 使 id_load_wait 置位。更新的同目标 EX 写者优先。核对使用位并排除 x0。保持 IF/ID，禁止 ID/EX 入队，较老令牌仍按本地握手推进；load 正常移交时允许消费者同沿入队。EX 原有 load_wait 保留为本级保护。[逐拍握手与实测](../experiments/hazard_detection/verification.md)

## 03.12 跳转与分支冲刷

[branch_flush](../../../../rtl/cores/rv32/pipeline5/core/control/branch_flush.sv) 将 EX 的单拍重定向同时用于取指级和流水边界。当拍取走 IF/ID、禁止 IF/ID 与 ID/EX 入队，重定向指令经正常握手进入 EX/MEM。cancel_ex 由 stop 或 MEM 完成令牌的故障产生，先于 WB 的 stop 取消 EX 输出，WB 受背压时同样有效。[时序与错误路径检查](../experiments/branch_flush/verification.md)

## 03.13 RV32I 整核与存储器适配

[rv32im_pipeline_core](../../../../rtl/cores/rv32/pipeline5/core/rv32im_pipeline_core.sv) 仅作连接，id_hold 与 ex_hold 接低。指令端增加 rsp_error，由[取指适配器](../../../../rtl/cores/rv32/pipeline5/memory/instruction_memory_adapter.sv)对错位和越界地址置位且不使能 ROM。综合后重定向至取指请求的组合路径约 13.4 ns，不满足 10 ns。当前按 50 MHz 推进，后续优化不加拍、不改微架构。[退休对比与时序](../experiments/rv32im_pipeline_core/verification.md)

## 03.14 弹性乘法器

[multiplier_pipelined](../../../../rtl/cores/rv32/pipeline5/core/mdu/multiplier_pipelined.sv) 三级分别寄存 33 位操作数、四个 17×17 部分积和所选结果，采用与流水寄存器相同的 valid/ready 与 flush 语义。单次请求和后端排空由 03.16 的控制负责。[时序与验证](../experiments/multiplier_pipelined/verification.md)

## 03.15 恢复除法器

[divider_restoring](../../../../rtl/cores/rv32/pipeline5/core/mdu/divider_restoring.sv) 一次处理一笔，STEPS 设定每拍步数。接受沿只寄存原始操作数，随后一拍处理符号和除零。握手与 flush 语义同乘法器。[配置对比与验证](../experiments/divider_restoring/verification.md)

## 03.16 MDU 接入

[execution_control](../../../../rtl/cores/rv32/pipeline5/core/control/execution_control.sv) 用一个 issued 位保证每条 M 指令只请求一次，结果与 ID/EX 释放、EX/MEM 写入发生在同一沿。请求以前递就绪且未取消为条件。请求发出后，更老的指令已无故障，因此不会再被取消，只有复位会打断。ENABLE_M=0 时译码为非法指令且不生成 MDU。[时序与验证](../experiments/execution_control/verification.md)
