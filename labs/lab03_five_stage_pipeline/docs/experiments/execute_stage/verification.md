# execute_stage（EX）03.6 验证记录

[RTL](../../../../../rtl/cores/rv32/pipeline5/core/execute/execute_stage.sv) · [EX/MEM 载荷](../../../../../rtl/cores/rv32/pipeline5/core/execute/execute_pkg.sv) · [自检平台](../../../../../verification/cores/pipeline5/tb/execute_stage_tb.sv) · [运行脚本](../../../../../scripts/simulation/pipeline5/run_execute_stage.sh)

## 接口和时序

组合 EX 从 decoded 接收 ID/EX 载荷。输入 rs1_data 和 rs2_data 为最终操作数，后续前递逻辑需在进入本模块前替换这两个字段。阻塞期间由上游保存操作数。EX/MEM 用 pipeline_register 保存 executed，WIDTH 取 $bits(execute_pkg::ex_mem_t)。

- rst_n 为低或 flush 有效时取消当前 EX 指令，in_ready 与 out_valid 同时拉低。flush 供更老指令取消当前 EX 使用。当前 EX 发出的 redirect 只清年轻指令，接入时禁止反馈至本模块的 flush。
- 正常情况下 out_valid 跟随 in_valid，in_ready 跟随 out_ready。假设周期 N 的 JAL 遇到下游阻塞，目标和链接值已可见，redirect_valid 为零。周期 N+1 若 out_ready 拉高，EX/MEM 在上升沿接收该指令，前端同沿接受重定向，上游随后移除该指令。
- 复用公共 alu。A 选 rs1、PC 或零，B 选 rs2 或立即数。Lab 01 branch_unit 独立比较两个寄存器，next_pc_logic 对采用的分支和 JAL 使用 PC 加立即数，对 JALR 使用 rs1 加立即数并清除最低位。链接值始终为 PC+4，地址加法按 32 位回绕。
- 复用 Lab 01 load_store_unit 的对齐输出，输入为未经故障门控的读写意图。字节任意对齐，半字要求偶地址，字要求低两位为零。mem_addr 为有效字节地址，store_data 保留原始 rs2。MEM 负责地址范围、字节通道、实际请求和读返回。load 的 result 是地址，前递须等待 load 数据就绪。
- 上游停止原因随有效令牌传递，优先于本级对齐检查。错误保留目标 next_pc 或 mem_addr，禁止重定向、RF 写意图和访存使能。下游仅在握手时采样有效载荷。当前 PC 的取指错误由上游提供。

## 复现和覆盖

仓库根目录执行 `bash scripts/simulation/pipeline5/run_execute_stage.sh`。测试平台经 decode_stage 写入 x1、x2 后送入真实指令编码，组合连接 ID 和 EX。独立综合仅包含 EX 及其依赖。

| 类别 | 向量数 | 自检内容 |
|---|---:|---|
| ALU | 13 | 十种寄存器运算、负立即数、LUI、AUIPC，检查移位截断和符号 |
| 分支 | 36 | 六种条件 × 三种极值关系 × 两种偏移，核对负偏移及未采用时忽略 +2 错位目标 |
| 跳转 | 9 | JAL 背压与放行、PC 回绕、错位、JALR 四种低位和加法回绕、跳转到顺序地址且 rd=x0 |
| 访存 | 33 | 五种 load 和三种 store 各四个字节位置，另测 lw x0，核对负偏移、写数据和故障门控 |

另外检查 flush、气泡、复位、取指错误、非法指令、ECALL 和 EBREAK。测试平台用延时控制组合采样，尚待整核回归验证连续传输、前递和流水冲刷。

## 实测结果

输出目录 build/execute_stage/run.n4mAvvRU。首次 Icarus 编译不支持测试平台中的 continue，改用合法 funct3 条件筛选。沙箱中 XSim 加载快照出现 Tcl 异常，在沙箱外重跑最终脚本，退出码 0。

- Icarus 和 XSim 2024.1.1 均通过 91 组向量及附加检查。compile.log、iverilog.log、xvlog.log、xelab.log、xsim.log 无警告或错误。execute_sim.wdb 非空。
- Vivado 2024.1.1 对 xc7z020clg400-1 独立综合，utilization.rpt 记录 760 LUT、58 CARRY4、0 FF、0 BRAM、0 DSP。组合模块未包含边界寄存器。0 错误、0 严重警告、27 条普通警告。vivado.log 中 Synth 8-7129 对 13 个未使用位各报告两次，包含 JALR 目标逻辑丢弃的 bit 0 和供后续前递比较使用的两个源编号及两个使用位。Synth 8-7080 表示未达到并行综合条件。
- 尚无带寄存器的 10 ns 路径报告，布局布线和板测待执行。
