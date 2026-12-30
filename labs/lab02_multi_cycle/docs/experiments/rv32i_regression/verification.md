# rv32im_multicycle_system — Step 08 定向回归

XSim 2024.1.1 和 Icarus Verilog 11.0 各通过 49 个程序。每种仿真器记录 277 次提交、49 次预期停止，326 行事件按空白分列并统一大小写后逐字段一致。两次运行均无意外故障、超时、断言失败或参考差异。

## 复现与定位

在本架构目录执行。依赖 Bash、Python 3、riscv64-unknown-elf GNU Binutils 和对应仿真器。XSim 在受限环境中启动时出现 Tcl 异常，在沙箱外重跑通过。

~~~bash
set -e
for sim in xsim iverilog; do
    bash scripts/regression/multi_cycle/run_rv32i_regression.sh "$sim"
    for unit in synchronous_instruction_memory synchronous_data_memory rv32im_multicycle_core rv32im_multicycle_system; do
        bash scripts/simulation/multi_cycle/run_unit_tb.sh "$unit" "$sim"
    done
done
~~~

[运行脚本](../../../../../scripts/regression/multi_cycle/run_rv32i_regression.sh) 在 build/rv32i_regression/仿真器/run.*/ 保存各程序的 .S、.o、.bin、合并镜像 images.txt、仿真日志、trace.txt 和 comparison.log。此次运行目录后缀分别为 run.0PdYbcXP 和 run.MPYB9TLo。程序编号按生成顺序从零开始。比较器首个差异会列出程序名、字段号、期望和实际事件，缺失及多余事件也会失败。

[监视器](../../../../../verification/cores/multi_cycle/tb/rv32i_regression_tb.sv) 在提交上升沿的非阻塞更新前采样。提交行依次为程序编号、拍数、顺序号、PC、指令、下一 PC、写使能、目的寄存器、写回值、有效地址、读掩码、写掩码、读字、写字。前两列十进制，后续数字十六进制。停止行依次为编号、拍数、halt、原因、故障 PC、指令、故障地址、指令有效位、数据首字和尾字。

[Python 参考](../../../../../software/tests/multi_cycle/rv32i_regression.py) 按汇编源操作数解释程序，从 GNU 汇编镜像读取期望指令字，独立计算下一 PC、寄存器与小端存储器状态。每个程序先写后读通用寄存器，x0 固定为零。首尾数据字分别初始化为 0x80ff7f01 和 0x12345678。检查有效访存地址、加载原始字及写选通字节。另在内存中分别翻转顺序、PC、指令、写回值、有效写字节和停止原因，比较器均拒绝，未选通字节的变化按掩码忽略。

## 覆盖与结果

| 项目 | 检查结果 |
|---|---|
| 正常提交 | 38 种助记符全部命中。277 条合计 1437 拍，仅统计正常提交路径。加载 7 拍，FENCE 3 拍，其余 5 拍。 |
| 计算与寄存器 | 0、1、−1、有符号两端、交替位、寄存器移位 0/31/32、立即数两端、回绕、x0、全部写回目标、源与目的重合及依赖链。 |
| 控制流 | 六种分支各取与不取，前后向、未取错位、JAL 丢弃链接、JALR 同寄存器读写与清位、调用返回、B/J 偏移边界、目标错位和提交后取指越界。 |
| 存储 | 全部字节及半字通道、符号扩展与零扩展、I/S 偏移边界、首尾地址、越界别名与非法写保护。循环逐次加载、累加、写回，独立求和为 55。 |
| 停止 | 17 次非法指令（含禁用的 8 种 M 编码）、12 次 EBREAK、1 次 ECALL、5 次指令错位、4 次取指越界。加载和存储各 3 次越界、2 次错位。每次核查首次故障元数据和随后 4 拍静默。 |
| 补充检查 | 另一个 System 以 RESET_PC=2 检查错位取指及请求抑制。双仿真器分别复跑 IMEM 10 拍、DMEM 64 拍、Core 副作用保护和 Step 07 冒烟程序，共 8 次通过。覆盖读保持、READ_FIRST、存储和加载写回阶段复位。 |

本步仅新增验证代码。Step 07 的独立综合时序违例仍存在。完整 RV32IM 随机差分、状态转换覆盖和官方测试子集待后续验证。
