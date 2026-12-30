# memory_stage（MEM）与 data_memory_adapter — 03.7 验证记录

[访存级](../../../../../rtl/cores/rv32/pipeline5/core/memory/memory_stage.sv) · [MEM/WB 载荷](../../../../../rtl/cores/rv32/pipeline5/core/memory/memory_pkg.sv) · [RAM 适配器](../../../../../rtl/cores/rv32/pipeline5/memory/data_memory_adapter.sv) · [自检平台](../../../../../verification/cores/pipeline5/tb/memory_stage_tb.sv)

## 地址与数据

两模块共享 DMEM_BASE（默认 0x10000，按字对齐）和 DMEM_ADDR_WIDTH（默认 13，合法 1 至 30）。连接时由系统传递同一配置。窗口为左闭右开区间 [BASE, BASE + 4 × 2^AW)，上界使用 33 位，最大允许 2^32。MEM 先比较完整字节地址，再由适配器减基址并取偏移的 [AW+1:2]。自然对齐且窗口按字对齐，合法访问的所有字节均在同一字内。适配器仅接收已经过 MEM 检查的请求。

复用 Lab 01 load_store_unit。小端 SB 选择地址低两位指定的单通道，SH 选择掩码 0011 或 1100，SW 为 1111。写数据按通道移位。LB/LH 符号扩展，LBU/LHU 零扩展，LW 直接返回。load 到 x0 仍需访问。completed.result 为 load 扩展结果或 EX 的 ALU/链接值。mem_rdata 是原始对齐字，mem_rmask 指示读取通道。store 使用 mem_wstrb 和 mem_wdata，返回旧字仅作确认，读轨迹置零。

异常沿有效载荷传递，优先级依次为已有停止原因、错位、越界。保留字节地址并清除寄存器写使能及访存掩码。EX 已取消错误访问的读写使能时也会保留原停止原因。解码侧负责产生合法且互斥的读写控制。非访存指令直接传给下游。

## 周期与握手

- EX/MEM 在 in_valid 且 in_ready 时释放指令。等待期间保持完整 executed。req_valid 受阻保持，读请求写掩码为零。请求接受后置 pending，直至响应与 MEM/WB 同沿握手。仅 out_valid 时采样 completed。
- 周期 N 请求握手，适配器只在该上升沿使能 Lab 02 synchronous_data_memory。store 同沿按字节写入，load 同沿启动读取。周期 N+1 可见 rsp_valid 和同步读值。若 out_ready 为低，pending 阻止重发，适配器保持响应。周期 N+K 下游就绪时完成该指令，次拍可发下一条访存。
- 同步低有效复位同时取消两端未完成握手，已写入的 RAM 内容保留。整核接入时，较老故障必须在年轻指令进入 MEM 前取消它，已接收的 store 无回滚机制。当前端口仅支持本地同步 RAM，每次已接受请求按序返回一次确认。

## 复现

从仓库根目录运行 `bash scripts/simulation/pipeline5/run_memory_stage.sh`。脚本按 [文件清单](../../../../../configs/pipeline5/memory_stage.f) 编译，执行 Icarus 默认窗口及高地址窗口、XSim 默认窗口，检查 PASS、错误、警告和波形，再以 [Vivado 脚本](../../../../../scripts/synthesis/pipeline5/synth_memory_stage.tcl) 对两个模块分别独立综合。

自检用逐字节参考数组核对 RAM 实际内容、读值、掩码与数据。每笔合法请求分别统计请求握手、响应握手、下游传输及 RAM 实际写沿。请求等待、响应延迟和下游背压分别注入，固定种子 0x8512cdef 驱动 128 次字节事务。额外覆盖连续同址 store/load 到 x0、上游错误、ALU 直通、请求接受前复位和等待响应时复位。

## 实测结果

最终脚本退出码 0，输出目录 build/memory_stage/run.S9LCJA5l。首轮沙箱内 XSim 加载快照时出现 Tcl 异常。补充高地址窗口与连续 store/load 检查后，在沙箱外运行完整脚本。

| 工具 | 字节窗口（含首尾） | 正常完成 | 错位或越界 | 真实写沿 |
|---|---|---:|---:|---:|
| Icarus | 0x00010000–0x00017fff | 173 | 20 | 79 |
| XSim 2024.1.1 | 0x00010000–0x00017fff | 173 | 20 | 79 |
| Icarus | 0xffff8000–0xffffffff | 173 | 20 | 79 |

每轮 173 次完成包含 79 次 store 与 94 次 load。另有一次 load 请求已接受，等待响应时复位取消。因此请求总数为 174，正常响应为 173。20 条本级故障包含 12 条错位（含同时越界）和 8 条越界。另测一条 EX 传入的错位令牌及一条非访存指令。各次实际写入与参考数组相符，无重复写入。compile.log、high_compile.log、iverilog.log、high.log、xvlog.log、xelab.log、xsim.log 通过脚本检查，memory_sim.wdb 非空。

Vivado 2024.1.1，xc7z020clg400-1，默认参数，两个独立综合顶层。资源报告分别为 memory_stage.rpt 和 data_memory_adapter.rpt。

| 顶层 | LUT | FF | RAMB36E1 | DSP | 普通警告 |
|---|---:|---:|---:|---:|---:|
| memory_stage | 204 | 1 | 0 | 0 | 1 |
| data_memory_adapter（含 RAM） | 4 | 1 | 8 | 0 | 41 |

两次综合均为 0 错误、0 严重警告。vivado.log 中两个顶层各有一条 Synth 8-7080，未满足并行综合条件。适配器另有 38 条 Synth 8-7129，分别对不参与默认本地字索引的地址高 17 位和低 2 位各报告两次。两条 Synth 8-6841 表明 13 位字索引超过工具并行字节写推断的 12 位阈值，Vivado 按独立 RAM 写使能分解存储阵列。综合报告为 8 个 RAMB36E1。尚待整核接入后验证较老故障取消、前递和退休比较。未执行布局布线、100 MHz 时序或板测。
