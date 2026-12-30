# control_unit — Step 06

[控制器](../../../../../rtl/cores/rv32/multi_cycle/core/control_unit.sv) · [逐拍自检](../../../../../verification/cores/multi_cycle/tb/control_unit_tb.sv) · [状态编号与控制字](../../../../../rtl/cores/rv32/multi_cycle/core/control_pkg.sv) · [数据通路约定](../datapath/verification.md)

## 本步边界

控制器仅保存一个五位 state 寄存器。下一状态和 fault_event 由组合逻辑产生，另一段组合逻辑生成 ctrl_t 与 retire_valid。沿用冻结接口。control_unit 只发出当前指令的事件，首次故障信息、提交序号和地址权限计算由后续 Core 提供。单元验证连接真实译码器，直接激励地址、对齐、分支及握手反馈。此处没有运行 CPU 程序。

## 反馈与门控

| 消费反馈的阶段 | 候选值与判定 | 被禁止的动作 |
|---|---|---|
| S_IF_REQ | PC+4 与 PC 低两位一致，用 target_misalign 检查对齐。fetch_valid 检查当前 PC 的完整取指范围 | 出错时禁止 IMEM 请求、PC 递增与 InstrPC 捕获 |
| S_ID | 先看 legal，再按类别分派。普通 FENCE 在此提交。非法、ECALL、EBREAK 的原因各异 | 停止或 FENCE 均不锁存 A/B |
| S_EX_MEM | A+立即数由共享 ALU 当拍计算。先查 data_misalign，再查 data_valid。ALUOut 仅在二者允许时捕获 | 出错时禁止捕获及后续访存 |
| S_MEM_RD_REQ / S_MEM_WR | 对锁存的 ALUOut 再检查 data_valid。读时只有 dmem_en，写时 dmem_en 与 dmem_we 同时为 1 | 若权限撤销，禁止总线请求与提交 |
| S_EX_BRANCH | 用 SUB、SLT 或 SLTU 比较 A/B，PC 源保持 ALUOut。仅 branch_taken 时检查目标 | 未跳转时保持 PC 并提交。已跳转且未对齐时禁止更新及提交 |
| S_EX_JAL / S_EX_JALR | 分别选择 InstrPC+imm、清 bit0 后的 A+imm。只有下一次取指才看目标范围 | 未对齐禁止跳转、链接和提交 |

下一阶段的地址校验必须按当前 state 选择输入。EX_MEM 取 alu_result，读请求与写请求取 aluout。data_valid 表示整次访问合法，计算独立于 dmem_en、dmem_we。EX_MEM 的使能和写回源保持默认，以便 LSU 使用当前和。选择 ALU 运算与候选 PC 的信号在禁止 pc_write、aluout_write 时仍需保持。数据对齐和分支反馈只在对应状态消费。后续 Core 还须对复位、故障和实际写掩码做最终门控。

故障发生拍立即关闭 12 个使能及提交，并发出一次原因，下一拍进入 S_FAULT 自环，fault_event 回到 NONE。同步低有效复位在时钟沿前立即撤销许可，状态只在上升沿返回 S_IF_REQ。寄存器写回 rd 为零时 reg_write 为零，指令仍提交。

## 自检与结果

在仓库根目录运行。控制器测试按指定的当前态、目的态、全部 12 位使能、故障码、提交和数据选择逐拍核对；每拍临时拉低复位并在同一周期释放，检查沿前抑制及组合逻辑恢复。单独的跨沿复位覆盖正在存储、待捕获、待写回、等待完成与停止。故障后持续改变输入，验证 FAULT 只通过复位退出。

~~~bash
set -e
for sim in xsim iverilog; do
    for unit in control_unit control_pkg datapath multicycle_decoder multicycle_lsu synchronous_instruction_memory synchronous_data_memory; do
        bash scripts/simulation/multi_cycle/run_unit_tb.sh "$unit" "$sim"
    done
done
~~~

XSim 2024.1.1 与 Icarus Verilog 11.0 各通过上述七次运行，14 次编译、展开和仿真均退出 0。最终日志均含完整 PASS 行，无编译、展开或仿真警告和错误。

| 范围 | 每种仿真器的检查 |
|---|---|
| RV32I | 38 种正常指令路径。R/I、LUI/AUIPC、Store、Branch、JAL/JALR 各 5 拍，Load 7 拍，FENCE 3 拍。检查 x0、六种分支 × taken 和对齐四种组合、对齐但越界转移延迟到下一拍报错 |
| 例外 | 取指同时错位和越界、访存错位优先、请求阶段拒绝、非法编码、FENCE.I、ECALL、EBREAK。M 关闭时全部 8 个编码在 ID 拒绝 |
| 状态 | RV32I 覆盖编号 0–15 与 19，正常提交 53 次。仿真强制注入 20–31 的全部 12 种未使用编码，均进入 INTERNAL_STATE，禁止副作用。故障原因枚举 11 个值含 NONE 全覆盖 |
| 保留握手 | 只在独立探针中切换到 ENABLE_M=1 的译码输出，模拟 busy、done，核对启动阻塞、单次启动、等待保持、完成锁存、复位取消。增加 1 次模拟提交，覆盖状态 16–18。没有乘除运算或实际 MDU 延迟验证 |
| 合计 | 559 个上升沿，54 次提交，34 条故障路径，20 个逻辑状态均检查复位门控。12 个强制编码另计 |

最终控制器日志在 build/legacy/multi_cycle/control_unit/xsim/run.QkS0RP18/ 和 build/legacy/multi_cycle/control_unit/iverilog/run.B7ZWa17s/。其余回归按 build/模块名/仿真器/run.*/ 分目录保存。初版平台的分支标志残留、FAULT 覆盖掩码和保留握手激励选择曾触发自检。现按阶段独立驱动标志，RV32I 位图包含编号 19，握手探针仅在专用用例开启。XSim 拒绝将裸位向量直接强制赋给枚举及对变量分段强制赋值。最终用 packed union 保留枚举类型并通过同类型网线注入完整编码，两种仿真器都执行了全部 12 次检查。

## Vivado 独立综合

在架构目录执行以下命令，原始日志和检查点保存在独立目录中。

~~~bash
set -e
src="$PWD/scripts/synthesis/multi_cycle/synth_control_unit.tcl"
mkdir -p build/multi_cycle/control_unit/synth
cd "$(mktemp -d build/multi_cycle/control_unit/synth/run.XXXXXXXX)"
vivado -mode batch -source "$src"
grep -Fx 'PASS: synthesized control_unit' vivado.log
test -s control_unit.dcp
~~~

Vivado 2024.1.1，xc7z020clg400-1，本次输出位于 build/legacy/multi_cycle/control_unit/synth/run.d0h3dNyH/。综合退出码 0，无错误、严重警告、锁存器或 LUTLP-1 违规。utilization.rpt 报告 92 个 Slice LUT、5 个 FF、零 BRAM、零 DSP。loops.rpt 只包含独立控制器的组合环检查，不覆盖未来的整核反馈连接。

timing_summary.rpt 在 10 ns 时钟、零外部输入输出延迟下给出 WNS 4.256 ns、WHS 0.090 ns、TNS/THS 均为零。最差建立路径为状态寄存器至 next_state 输出，最差保持路径为 data_valid 至状态寄存器。Vivado 提示独立时钟未设置 HD.CLK_SRC，时钟偏斜估计受限。其余警告涉及控制器未读取的 rs1、rs2、funct3 字段及未达到并行综合条件。独立控制器的正裕量不能消除 Step 05 数据通路的负裕量。布线、整核时序及板级检查仍待后续阶段。
