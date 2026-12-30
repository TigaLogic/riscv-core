# forwarding_unit（03.10）双源前递与 EX 阻塞保存

[RTL](../../../../../rtl/cores/rv32/pipeline5/core/control/forwarding_unit.sv) · [局部控制接线](../../../../../rtl/cores/rv32/pipeline5/core/control/pipeline_control.sv) · [单元自检](../../../../../verification/cores/pipeline5/tb/forwarding_unit_tb.sv) · [级间自检](../../../../../verification/cores/pipeline5/tb/pipeline_control_tb.sv)

## 输入、选择和生命周期

在 ID/EX 槽输出 resident 与 execute_stage 输入 operands 之间解析两个源，只替换 rs1_data 和 rs2_data。生产者取 EX/MEM 和 MEM/WB 的槽有效位、寄存器写意图、目的编号和结果。EX/MEM 另提供 mem_read。WB 即使受 commit_ready 阻塞，槽内结果仍可前递。WB→ID 继续按实际退休写事件旁路。

每个源独立比较。消费者必须占用 ID/EX、使用该源且未被复位或停止取消。生产者须有效、有写意图、目的非 x0、编号相符。非法或故障令牌的写意图由 EX 和 MEM 清除。无效槽携带的旧编号无效。

| 条件（按优先级） | 行为 |
|---|---|
| EX/MEM 命中 load | 阻止 EX 消费，屏蔽较老同名 WB，等待 load 进入 MEM/WB |
| EX/MEM 命中非 load | 使用 EX 的 ALU 或链接结果 |
| MEM/WB 命中 | 使用最终写回值，含 load 提取或扩展后的数据 |
| 生产者离开且当前源有保存值 | 使用该槽对应源的保存值 |
| 其他 | 使用 ID 已读取的值，含 WB→ID 旁路 |

load_wait 是两路未就绪标志的或。等待期间操作数载荷仅供内部解析，ex_valid 为零。合并外部 ex_hold 后，同时禁止 EX 展示有效指令和 ID/EX 出队。未就绪源不会缓存旧 WB，另一源仍可独立保存。这里提供 EX 本地等待，ID 侧 load-use 检测在 03.11 接入。

保存依据为原始槽占用 idex_valid。只要槽内指令未被消费，已有可用前递就可锁存。两个 32 位数据和两个有效位独立更新。ex_fire、空槽、复位或 stop 清空保存有效位。消费和替换同沿时，新指令从空保存状态开始。ID/EX 原始载荷始终保存在弹性槽内；已解析的操作数在等待消费期间保持不变。

## 最新写者与分拍到达

| 周期 | EX/MEM | MEM/WB | EX 行为 |
|---|---|---|---|
| N | 写 x5=13 | 写 x5=7 | add x6,x5,x5 的两个源选 13，即使 ex_hold=1 也能保存 |
| N+1 | 空 | 写 x5=13 | 两源仍为 13 |
| N+2 至释放 | 空 | 空 | 使用保存值，消费时 x6 得到 26 |

独立源示例：load x2 在 MEM 等待五拍，较老 WB 提供 x5=7 后离开。响应进入 WB 时提供 x2=0xdead0000，EX 仍局部保持。两个生产者都离开后，消费者执行 x7=x5+x2，结果 0xdead0007。另测同名旧写 x2=9 被较新 load 遮蔽，响应进入 WB 前 EX 禁止执行，之后双源相加得到 0x2468acf0。

## 自检和复现

在仓库根目录运行：

```bash
bash scripts/simulation/pipeline5/run_forwarding_unit.sh
bash scripts/simulation/pipeline5/run_pipeline_control.sh
```

- 单元平台固定两个不同的生产者数据值。枚举消费者有效位、双源使用标志、生产者有效及写使能、load、源别名、x0、不同目标等 8,192 组，独立参考表先计算旧值再覆盖为新值。再做 28 次跨拍检查，覆盖 flush、复位、替换、同名 load、双源分拍到达、x0。比较完整 ID/EX 载荷和 load_wait。
- 级间平台连接真实译码、执行、同步数据 RAM、MEM 和 WB。检查双写 x5 后保持 7 拍、真实 MEM 背压、WB 受阻时仍可用、不同拍返回的两路源、同拍替换、store 地址与数据、JAL 链接值、BEQ 比较和 JALR 目标。受阻时分别核对原始槽和已解析操作数，未就绪 load 可以在数据到达后解析。分支与跳转仅观察 EX 输出，前端重定向和冲刷留给 03.12。
- 回归保留 03.9 的六种故障与年轻 store 碰撞、较老 store 排空、复位和独立随机流。波形查看 slots.idex_valid、slots.resident、slots.forwarding.mem_hit、wb_hit、saved、saved_data、slots.load_wait、ex_valid、ex_ready、operands 及 commit。

## 实测结果

最终单元运行目录 build/forwarding_unit/run.xdjBzcqy，级间运行目录 build/pipeline_control/run.wyw5XSw0。首次沙箱中 XSim 加载快照出现 Tcl 异常，最终在沙箱外运行完整脚本。初版接口传入完整生产者载荷，独立综合提示大量未使用位。改为仅传写者字段后重新完成两套回归和综合。

Icarus 与 XSim 2024.1.1 各通过 8,220 项单元检查及级间定向自检；各通过 6 次故障与年轻 store 碰撞，随机段各退休 257 条、发出 125 次请求、发生 86 次真实 RAM 写入、输入受阻 295 拍。两目录的 compile.log、iverilog.log、xvlog.log、xelab.log、xsim.log 通过脚本检查，forward_sim.wdb 与 control_sim.wdb 均非空。

Vivado 2024.1.1，xc7z020clg400-1，独立综合结果取自两目录的 utilization.rpt、vivado.log。

| 顶层 | LUT | FF | BRAM | DSP |
|---|---:|---:|---:|---:|
| forwarding_unit | 184 | 66 | 0 | 0 |
| pipeline_control（含四槽和前递） | 130 | 791 | 0 | 0 |

两个顶层各有 0 错误、0 严重警告、1 条 Synth 8-7080（未达到并行综合条件）。层次边界不同，联合综合能够利用真实连线及寄存器，资源按各顶层分别报告。四槽原有 725 FF，本次增加 64 位数据和 2 个保存有效位。未执行整核时序、布局布线或板测。
