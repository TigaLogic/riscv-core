# branch_flush（03.12）跳转、分支与错误路径冲刷

[冲刷控制](../../../../../rtl/cores/rv32/pipeline5/core/control/branch_flush.sv) · [流水控制](../../../../../rtl/cores/rv32/pipeline5/core/control/pipeline_control.sv) · [执行级](../../../../../rtl/cores/rv32/pipeline5/core/execute/execute_stage.sv) · [取指级](../../../../../rtl/cores/rv32/pipeline5/core/fetch/fetch_stage.sv) · [联合自检](../../../../../verification/cores/pipeline5/tb/branch_flush_tb.sv)

## 冲刷规则

branch_flush 为纯组合逻辑，接在 fetch_stage、decode_stage、execute_stage 与 pipeline_control 之间。EX 仅在下游接收正常采用的跳转或分支时给出一拍 redirect_valid，IF 与流水边界使用同一事件。

| 输出 | 作用 |
|---|---|
| cancel_ex | stop 或 MEM 中已完成的故障令牌有效时置位，接 execute_stage.flush，禁止较年轻的 EX 输出和重定向 |
| slot_fetch_valid | 冲刷当拍禁止新指令进入 IF/ID |
| slot_id_hold、slot_id_ready | 冲刷当拍解除 ID 阻塞并强制取走 IF/ID，使其清空 |
| slot_decode_valid | 冲刷当拍禁止 ID 中的年轻指令进入 ID/EX |

后三类由 cancel_ex 或 redirect_valid 触发。重定向指令自身仍按正常握手由 ID/EX 进入 EX/MEM，链接值和退休不受影响，因此不能用 pipeline_control.stop 代替本模块。

MEM 才发现的越界访问要到下一拍进入 WB 后才产生 stop。[memory_pkg](../../../../../rtl/cores/rv32/pipeline5/core/memory/memory_pkg.sv) 新增的 has_fault 函数汇总 MEM 完成令牌的全部故障位，供 memory_fault 使用。即使 WB 受背压，较老的故障也优先于 EX 中的年轻跳转。

## 重定向时序

下表取自 mode 0 仿真的逐拍输出，指令存储器次拍返回，无额外背压。

| 周期 | 目标路径 | 旧路径 |
|---|---|---|
| N | EX 发出重定向 | 取指输出屏蔽，IF/ID 清空，ID 禁止入队 |
| N+1 | 请求目标 PC | 流水槽中已无年轻指令，在途响应标记为丢弃 |
| N+2 | 返回目标指令 | |
| N+3 | 取指级输出目标指令 | |
| N+4 | 进入 IF/ID | |
| N+5 | 进入 EX | |

两次有效 EX 之间有 4 个空拍。旧请求受阻或响应延迟时可能更长。

## 测试与复现

从仓库根目录运行：

```bash
bash scripts/simulation/pipeline5/run_branch_flush.sh
```

测试平台连接实际的五个流水级、流水控制和同步数据 RAM，指令端使用按序返回的总线模型，共 24 个场景。

- 场景 0–3 覆盖冲刷时 EX、ID 受阻，以及旧路径请求在重定向后才被接受、旧响应在重定向后返回和与重定向同拍返回。旧响应附带取指错误，确认不会误停机。
- 场景 4–19 使用固定种子随机化取指、数据请求、响应、退休及局部阻塞。
- 场景 0–19 轮换六种分支，各含一次采用和一次不采用，并执行 JAL、JALR（清 bit 0）和一个回跳循环。
- 场景 −1 与 −4 在 WB 受阻 4 拍时，分别用 ECALL 和越界 load 压制年轻 JAL。场景 −2 与 −3 检查 JAL、JALR 目标错位，不重定向、不写链接寄存器。
- 逐拍检查重定向来源、目标和次数，冲刷后槽占用，目标首条交付，退休顺序与 next_pc，RF 写事件和实际 RAM 写沿。错误路径放置 store 与写 x31 指令，末尾核对 RAM 和 x31 未变。

### 变异检查

在临时副本中逐项注入错误，仓库 RTL 未改动。使用 Icarus 运行同一测试平台。

| 注入的错误 | 结果 |
|---|---|
| 忽略 MEM 故障 | 检出 |
| 重定向不触发冲刷 | 检出 |
| 保留 ID/EX 入队 | 检出 |
| 保留 id_hold | 检出 |
| 取指级不标记旧在途响应 | 检出 |
| EX 受阻时提前重定向 | 检出 |
| execute_stage 忽略 flush | 检出 |
| cancel_ex 忽略 stop | 未检出，stop 已由 pipeline_control 屏蔽 ID/EX |
| 不强制 slot_id_ready | 未检出，重定向握手时 ID/EX 已可接收，load-use 等待已解除 |
| 不屏蔽 slot_fetch_valid | 未检出，fetch_stage 在重定向当拍已屏蔽输出，故障时误入的令牌随后由 stop 清空 |

后三项经分析在当前连接下属于冗余保护，测试平台无法单独证明其必要性。

## 实测结果

最终脚本退出码 0，输出目录 build/branch_flush/run.1NGkMsnm。

- Icarus 与 XSim 2024.1.1 结果一致，24 个场景共 100 次重定向，其中 80 次重定向当拍 IF/ID 有指令被取消，352 次正常退休，208 次 RF 写入，44 次 RAM 写入。
- compile.log、iverilog.log、xvlog.log、xelab.log、xsim.log 通过脚本检查，branch_sim.wdb 非空。
- Vivado 2024.1.1 对 xc7z020clg400-1 独立综合 branch_flush，使用 5 LUT、0 FF、0 BRAM、0 DSP，0 错误、0 严重警告和 1 条 Synth 8-7080（未达到并行综合条件）。

memory_pkg 修改后重跑其使用者，三个脚本退出码均为 0，仿真计数和资源用量与原记录一致。

| 脚本 | 输出目录 |
|---|---|
| run_memory_stage.sh | build/memory_stage/run.OQV3xXK4 |
| run_writeback_stage.sh | build/writeback_stage/run.XtYtlOtL |
| run_pipeline_control.sh | build/pipeline_control/run.auwzXlT9 |

## 调试记录

- 运行目录 run.IiFeikj4 中 Icarus 报 wrong path reached EX。场景 −3 的错位 JALR 位于 MEM 时，其后的错误路径指令按顺序进入 EX，此时 cancel_ex=1、execute_valid=0，无输出和重定向。原断言只看 ex_valid，属于误报。现改为检查未取消的 EX 令牌，并新增两条断言，禁止被取消的 EX 产生输出或重定向，禁止错误路径指令进入 MEM。
- 运行目录 run.eMyv3cV7 与 run.fVG8cLQ0 中 XSim 加载快照出现 Tcl 异常。将 run.fVG8cLQ0 的同一快照原样复制到沙箱外运行即通过，与 RTL、测试平台和脚本无关。现象与 03.3 以来各记录中的沙箱异常一致，沙箱限制的具体机制未定位。

## 局限

- 尚无整核顶层，指令端为测试平台总线模型。接入 IMEM 适配器后需复验。
- redirect_valid 经冲刷逻辑到取指请求的组合路径尚无整核时序结果，未执行 100 MHz 布线或板测。
