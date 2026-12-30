# hazard_detection（03.11）ID 级 load-use 检测

[检测器](../../../../../rtl/cores/rv32/pipeline5/core/control/hazard_detection.sv) · [流水控制](../../../../../rtl/cores/rv32/pipeline5/core/control/pipeline_control.sv) · [单元自检](../../../../../verification/cores/pipeline5/tb/hazard_detection_tb.sv) · [级间自检](../../../../../verification/cores/pipeline5/tb/pipeline_control_tb.sv)

## 何时阻塞，何时放行

比较 ID 中有效指令实际使用的源。uses_rs1 和 uses_rs2 来自既有 decode_stage。按以下顺序对每个源判断，任一源需等待即置 id_load_wait。匹配要求生产者槽有效、指令有写意图且目标编号非零。

| 最新匹配写者 | ID 选择及下一拍可用值 |
|---|---|
| ID/EX 的 load | 等待。即使 WB 内已有旧值，较新的 load 仍未返回 |
| ID/EX 的其他写者 | 无 load 阻塞。该写者进入 EX/MEM 后可供前递 |
| EX/MEM 的 load | 正常数据进入 MEM/WB 的同沿允许消费指令进入 ID/EX |
| 其他 | 无 load 阻塞。继续使用 EX/MEM、MEM/WB 前递或 WB→ID 旁路 |

对较老的 MEM load，只有同一 rd 的更新 EX 写者可遮蔽它。例如 load 写 x2，随后 ADD 写 x3，下一条读 x2 和 x3 时，x2 仍需等待。若 ADD 写 x2，消费者应读较新的 ALU 结果。load_to_wb 取 memory_valid && memory_ready && completed.reg_write。已收到 RAM 响应但 MEM/WB 槽被挡时，数据仍未移交。访问错误清除写意图，消费者等待 stop 取消。

## 级间握手

ID/EX 驻留令牌用原始 idex_valid 判定，避免 ex_hold 隐藏写者。ID 持续译码，在 IF/ID 满时通过 decode_ready 拉低向上游施加背压，同时屏蔽 ID/EX 入队有效位。只屏蔽 ready 会让空槽误采样，只屏蔽 valid 可能丢掉消费者，反馈屏蔽 id_valid 则会影响译码的源使用位。较老指令仍可独立出队。reset 与 stop 由原有弹性槽优先处理。

| 周期 | 生产者 | 直接消费者 |
|---|---|---|
| N | EX 中的 load，允许推进 | 保持 IF/ID，禁止入队 |
| N+1 | MEM 发出请求 | 继续等待 |
| N+2 或更晚 | 响应有效但 MEM/WB 无空位 | 继续等待 |
| T | 响应与 MEM/WB 完成握手 | 若 ID/EX 可接收且无其他阻塞，同沿入队 |
| T+1 | load 在 WB，允许暂缓退休 | EX 使用 WB 最终值，必要时由 03.10 保存 |

无额外背压的同步 RAM 下 T=N+2，直接消费者等两拍。T 拍外部 id_hold 或槽未就绪仍能阻止传输。消费者继续等待时 WB→ID 同拍旁路和 RF 提供结果。没有依赖也可能因下游满而等待，不能将全部 fetch_ready 为零的周期归因于 load-use。

## 测试与复现

从仓库根目录运行：

```bash
bash scripts/simulation/pipeline5/run_hazard_detection.sh
bash scripts/simulation/pipeline5/run_pipeline_control.sh
```

- 单元枚举 10 个控制位的全部组合与 rs1、rs2、EX rd、MEM rd 各取 x0、x1、x2、x31 的笛卡尔积，共 262,144 项。参考模型逐源查找最新写者。另通过实际 decode_stage 检查 22 例，包括 store 数据和基址、分支双源、JALR、立即数字段重名、LUI、AUIPC、JAL、FENCE、M 禁用、取指错误、冲刷、气泡和 x0。
- 联测使用真实同步 RAM，按（请求等待，响应延迟，WB 背压）分别注入 (0,0,0)、(3,7,4)、(1,2,9) 拍。逐拍检查保持、响应可见但未经接收、同沿放行，下一拍令 WB 暂停退休，确认依赖的双源加法得到 0x2468acf0。检查一次请求、顺序退休和最终 RF。
- 另测 ADDI 立即数伪 rs2、LUI 两个伪源、load 到 x0 后读 x0、load 到 store 写数据、同名 ALU 遮蔽、越界 load 及 x0 目标故障。store 核对实际 RAM 字地址、写掩码、数据和真实写沿。
- 03.10 的两个直接 load 依赖序列随等待点移至 ID。核对受阻的 IF/ID 指令、空 ID/EX 和较早 WB 写回后的 ID 读值，保留首个合法 EX 结果、双源保存、退休和寄存器检查。额外断言任一有效 ID 互锁必须禁止两侧传输，未解析相关禁止逃逸至 EX。03.10 单元保留 EX 级等待保护的独立自检。
- 波形关注 slots.id_load_wait、slots.idex_valid、slots.resident、operation、memory_valid、memory_ready、completed.reg_write、decode_ready、ex_valid、commit 和 wb_fire。

## 实测结果

首次沙箱内执行 XSim 加载快照出现 Tcl 异常。沙箱外完整运行以上脚本，两个脚本均返回 0。单元输出目录 build/hazard_detection/run.vYOkrMIm，级间输出目录 build/pipeline_control/run.85PTOdYm。

Icarus 与 XSim 2024.1.1 分别通过 262,144 组判定、22 例译码和全部级间定向检查。两者均通过 6 次故障与年轻 store 碰撞；随机段分别退休 257 条、125 次请求、86 次实际写入、输入受阻 295 拍。随机段沿用原独立指令流，阻塞计数包含下游背压。两目录的 compile.log、iverilog.log、xvlog.log、xelab.log、xsim.log 均通过脚本检查；hazard_sim.wdb 和 control_sim.wdb 非空。

Vivado 2024.1.1，xc7z020clg400-1，独立综合。两份 utilization.rpt 与 vivado.log 记录如下。

| 顶层 | LUT | FF | BRAM | DSP |
|---|---:|---:|---:|---:|
| hazard_detection | 16 | 0 | 0 | 0 |
| pipeline_control（含前递、冒险检测与四槽） | 146 | 791 | 0 | 0 |

两个顶层各有 0 错误、0 严重警告和 1 条 Synth 8-7080（未达到并行综合条件）。与 03.10 的流水控制顶层相比增加 16 LUT，FF 数量不变。接入完整核后还需检查 MEM/WB 握手至 IF/ID 反压路径的实际时序，尚无 100 MHz 布线或板测结果。
