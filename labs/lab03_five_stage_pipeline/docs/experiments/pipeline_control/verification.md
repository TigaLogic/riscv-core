# pipeline_control（03.9）有效位、阻塞与停止

[RTL](../../../../../rtl/cores/rv32/pipeline5/core/control/pipeline_control.sv) · [测试平台](../../../../../verification/cores/pipeline5/tb/pipeline_control_tb.sv) · [运行脚本](../../../../../scripts/simulation/pipeline5/run_pipeline_control.sh) · [综合脚本](../../../../../scripts/synthesis/pipeline5/synth_pipeline_control.tcl)

## 接口和局部控制

复用四个 pipeline_register。IF/ID 保存 {PC, instr, error}，其余边界的位宽由 id_ex_t、ex_mem_t、mem_wb_t 的 $bits 决定。上升沿采样 valid 和 ready，同时为高时传输。rst_n 低时立即屏蔽握手，沿上清空占用。无效槽中的载荷可以保留旧值，判断副作用需看有效位。

| 边界 | 入队条件 | 消费条件 |
|---|---|---|
| IF/ID | fetch_valid 且 fetch_ready | id_valid 且 id_ready |
| ID/EX | decode_valid 且 decode_ready | ex_valid 且 ex_ready |
| EX/MEM | execute_valid 且 execute_ready | mem_valid 且 mem_ready |
| MEM/WB | memory_valid 且 memory_ready | wb_valid 且 wb_ready，故障接收也消耗令牌 |

id_hold 和 ex_hold 分别屏蔽槽向 ID 和 EX 的有效指示及消费，空槽仍可接收一项。持有期间下游可排空。级间模块的 in_ready 接本槽消费端，out_ready 来自下一槽入口。MEM 请求握手只置 pending，响应与下游同时就绪才消费 EX/MEM。测试平台将前端作为按序指令源，接入实际 ID、EX、MEM、WB、同步 RAM 适配器和 Lab 02 RAM。使用无 RAW 依赖的指令流，基址 x1 在每轮开始时先由 LUI 写回。

## stop 与 RAM 写沿

WB 级的 stop 由当前有效故障或已记录故障产生，独立于 commit_ready。stop 组合清除 IF/ID、ID/EX、EX/MEM 的输出有效位，下一上升沿取消这些槽。EX/MEM 的 mem_valid 直接驱动 memory_stage.in_valid，故障在 WB 时年轻请求无法拉高 req_valid。MEM/WB 的 flush 固定为零，stop 只禁止其替换，wb_ready 直接来自 writeback_stage.in_ready。故障不受自身 stop 反馈取消。

| 周期 | WB | MEM | 物理效果 |
|---|---|---|---|
| N | 较老 ADD 正常退休 | 故障令牌移向 WB，年轻 store 同沿进入 EX/MEM | RAM 不使能 |
| N+1 | 故障有效，stop 拉高 | 载荷仍是 store，mem_valid 已为零 | 即使 RAM 就绪也无请求和写沿 |
| 等待接收 | commit_ready 低，故障保留 | 年轻槽已清空 | 无退休、写回或访存 |
| 接收沿及以后 | 记录首故障，下一拍 WB 为空 | 禁止新令牌入队 | 停止至复位 |

顺序单槽保证故障还在 MEM 时，年轻 store 留在 EX 或更前级，无法抢先发请求。较老 store 已被接受时，MEM 占用至应答移交，年轻故障在其后等待。复位只取消未完成的事务，不能撤销已有 RAM 写沿。

## 自检方法

从根目录运行 `bash scripts/simulation/pipeline5/run_pipeline_control.sh`。测试在时钟沿前检查 req_valid、总线握手、adapter.ram.en 和写掩码，沿后验证 RAM 第 1 字仍为 0xcafe5678。每个阻塞槽保存上拍完整载荷并核对，另检查请求地址、掩码和数据保持。波形可查看 stop、commit、operation、mem_valid、req_valid、adapter.ram.en、adapter.ram.wstrb、wb_ready 和 fault_info。

- 六次定向碰撞依次为 ECALL、EBREAK、非法指令、load 未对齐、load 越界和 store 越界。WB 分别等待 0、4、2、3、1、5 拍。每例先排空 LUI 与 ADD，再核对故障 PC、原因和停止保持。每例均要求请求数与实际写数为零。
- 较老 store 先等待请求、再等待响应、再等待 WB，随后 ECALL 和年轻 store 相邻推进。要求仅发生一次合法请求和一次写入，较老 store 退休，年轻 store 被取消。另测复位取消等待返回的 load 和跟随它的年轻 store。
- 固定种子 0x541a8ce3，随机化输入气泡、ID/EX 局部保持、请求许可、响应延迟和 WB 就绪。按接受顺序核对每条退休 PC、指令、序号、写使能和 store 掩码，单独对比请求及真实写沿计数，停止送入后检查全部槽排空。

## 实测与限制

最终运行目录为 build/pipeline_control/run.s2CJGHew，脚本退出码 0。首次 Icarus 对包作用域限定类型的 $bits 计算出错误宽度，导致首条退休比较失败。显式导入三个类型再使用 $bits，保留宽度警告检查。沙箱内 XSim 加载快照出现 Tcl 异常，加入逐槽检查后在沙箱外重新执行完整脚本。

Icarus 和 XSim 2024.1.1 各通过上述六次同拍碰撞、较老 store 排空及复位测试。两者随机段各退休 257 条（包含初始化 LUI），125 次请求，86 次实际写入，295 拍输入有效但受阻。定向场景单独计数。compile.log、iverilog.log、xvlog.log、xelab.log、xsim.log 通过脚本检查，control_sim.wdb 非空。

Vivado 2024.1.1，xc7z020clg400-1，pipeline_control 独立综合。utilization.rpt 为 12 LUT、725 FF、0 BRAM、0 DSP。725 FF 对应 65、199、210、247 位载荷及四个占用位。vivado.log 显示 0 错误、0 严重警告，唯一普通警告 Synth 8-7080 为未满足并行综合条件。资源统计仅覆盖四个边界及门控。测试模块的同步 RAM、数据路径、WB 故障生成逻辑不在该综合顶层内。

stop 在本级阻止新取指响应进入 IF/ID。外部取指端口、跨级数据前递、load-use 等待和分支重定向仍需后续接入。未执行整核布局布线、100 MHz 时序或板测。
