# multicycle_mdu 与 rv32im_multicycle_system — Step 11

[MDU](../../../../../rtl/cores/rv32/multi_cycle/core/multicycle_mdu.sv) · [Core](../../../../../rtl/cores/rv32/multi_cycle/core/rv32im_multicycle_core.sv) · [封装自检](../../../../../verification/cores/multi_cycle/tb/multicycle_mdu_tb.sv) · [整核自检](../../../../../verification/cores/multi_cycle/tb/rv32im_integration_tb.sv) · [RV32IM 程序](../../../../../software/tests/multi_cycle/step11_mdu.S)

## 配置与握手

System 将 ENABLE_M 传给 Core。默认 0 时译码器在 ID 拒绝全部八个 M 编码，综合裁去 MDU。配置为 1 时，由原有控制器发起请求，数据通路提供锁存的 A/B，WAIT 完成沿捕获 MDUResult，下一拍写回和提交。基准 MMIO 仍关闭。

同步低有效复位优先。start && !busy && rst_n 在 E0 接受请求。op[2] 选择且只启动一个执行单元，子单元锁存运算及操作数，封装保存选择位。busy 取两个单元忙信号的或。done 和结果直接选择被选单元的寄存输出，捕获沿同时保存上一笔结果，使切换执行单元后仍能保持旧值。连续特殊请求可连续逐沿完成。忙时连同完成沿的请求均被忽略。

## 逐拍结果

XSim 2024.1.1 和 Icarus Verilog 11.0 各完成一次带取消的前缀及一次从复位开始的完整程序。两份日志中的 17 条 M 记录一致，含复位前已提交的一次 MUL。下表仅统计重启后的完整程序。以 IF 请求为第 1 拍，从取指到提交逐个上升沿计数。E0 是第 4 拍。捕获沿检查沿前 done 和 result，写回沿检查锁存结果及提交接口。

| 路径 | 次数 | 完成沿 | 捕获沿 | 提交沿 | WAIT 拍数 | 实测每条拍数 |
|---|---:|---|---|---|---:|---:|
| MUL、MULH、MULHSU、MULHU | 5 | E4 | E5 | E6 | 5 | 10 |
| 普通 DIV、DIVU、REM、REMU | 5 | E33 | E34 | E35 | 34 | 39 |
| 四种除零及 DIV、REM 的 MIN_INT 与 −1 | 6 | E0 | E1 | E2 | 1 | 6 |

16 条 M 指令合计 281 拍。另有 5 条各 5 拍的整数指令，共 21 次提交、306 拍。随后 PC 0x54 的 EBREAK 经 3 拍停机，故障信息指向 EBREAK。继续观察 40 拍未见额外请求、写回或提交。

- 封装检查八种运算、唯一分派、忙时切换操作码及输入、跨单元结果保持、紧邻重发、连续早完成、复位与启动同拍、乘法完成沿和除法中途取消。
- System 使用 RV32IM/ILP32 GNU 汇编镜像。逐拍检查 16 次启动、16 次结果捕获、16 次 M 提交，等待期间 IR、A、B 和原有结果寄存器保持。核对指令字、PC、下一 PC、顺序、写回以及无访存副作用。MUL → DIV 和 DIV → ADD 检查相关写回，MUL 写 x0 时核对内部乘积 −12、禁止 RF 写且照常提交。
- 启动完整程序前，在首次普通 DIV 的 WAIT 中施加同步复位，检查清除 busy、done 和提交序号，立即从复位地址重跑。后续逐拍检查未见取消请求的迟到结果或写回。
- 默认配置的 Core 对八个 M 编码逐一检查非法指令停止和无副作用。两种仿真器各通过 10 个单元或集成入口及 49 个 RV32I 程序。RV32I 每次回归核对 277 次提交、1437 个正常周期、38 种指令和 12 种分支结果。[Step 12](../rv32im_regression/verification.md) 补充整核定向、随机差分及功能覆盖记录。

## 复现

在仓库根目录执行。脚本需要 GNU RISC-V Binutils、Python 3、仿真器和 Vivado。共享的 Step 07 镜像与综合入口接受 rv32i 或 rv32im，省略参数沿用 rv32i。

~~~bash
set -e
for sim in xsim iverilog; do
    for unit in multicycle_mdu rv32im_integration control_pkg rv32im_multicycle_core \
        rv32im_multicycle_system control_unit datapath multicycle_decoder multiplier_dsp divider_iterative; do
        bash scripts/simulation/multi_cycle/run_unit_tb.sh "$unit" "$sim"
    done
    bash scripts/regression/multi_cycle/run_rv32i_regression.sh "$sim"
done
bash scripts/synthesis/multi_cycle/run_step07_synth.sh rv32im
bash scripts/synthesis/multi_cycle/run_step07_synth.sh
~~~

各仿真入口在 build/测试名/仿真器/run.*/ 保存编译、展开和仿真日志。整核的 xsim.log 或 simulation.log 用 M pc= 检索逐笔记录。镜像与反汇编位于 build/step11_mdu/run.*/，默认程序位于 build/step07_smoke/run.*/。综合目录 synth/ 含 vivado.log、各顶层 DCP、分层与总资源、时序及组合环报告。运行脚本检查综合完成标记、报告、DSP 和 BRAM 推断及组合环，时序需按报告单独判读。

## Vivado 2024.1.1 独立综合

xc7z020clg400-1，10 ns 时钟，输入输出延迟均为零。M 配置本次目录为 build/legacy/multi_cycle/step11_mdu/run.0hvIZQAl/synth/。三个顶层的 LUTLP-1 违规数均为零。各顶层单独综合，资源不可跨行相加。时序数值单位为 ns。

| 顶层 | LUT | FF | CARRY4 | DSP48E1 | RAMB36E1 | WNS | TNS | WHS | THS |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| multicycle_mdu | 470 | 372 | 67 | 4 | 0 | +5.070 | 0 | −0.327 | −58.182 |
| Core，M 开 | 1637 | 799 | 124 | 4 | 0 | −12.068 | −4812.062 | −0.327 | −20.928 |
| System，M 开 | 1597 | 726 | 116 | 4 | 14 | −10.641 | −3973.329 | +0.090 | 0 |
| Core，M 关 | 1198 | 395 | — | 0 | 0 | −11.495 | −7600.130 | −0.327 | −20.928 |
| System，M 关 | 1137 | 323 | — | 0 | 14 | −11.170 | −7085.826 | +0.210 | 0 |

默认配置对照目录为 build/legacy/multi_cycle/step07_smoke/run.AcP18HdC/synth/。两种模式的 ROM 镜像不同，内容可影响优化。RV32IM System 层次报告显示乘法器使用全部 4 个 DSP48E1，除法器使用 0 个，IMEM 与 DMEM 分别使用 6 和 8 个 RAMB36E1。

- MDU 最差建立路径从除法器商寄存器第 0 位到结果第 28 位，最差保持路径从 op[1] 到余数选择寄存器。保持违例 231 个端点。
- Core 最差建立路径从指令寄存器第 14 位到数据写端口第 0 位，保持路径从取指数据第 0 位到指令寄存器第 0 位。建立与保持违例分别为 584 和 64 个端点。
- System 最差建立路径从 IMEM 到提交接口的存储写数据第 0 位，共 516 个建立违例端点。保持检查通过。三个 M 配置顶层的脉宽检查均通过。
- 综合警告涉及乘法高位裁剪、未使用的端口位、DMEM 字节写实现与并行综合条件。Timing 38-242 提示独立综合缺少时钟源位置属性，时钟延迟和偏斜估算受限。10 ns 时序尚未收敛，布局布线与板级验证留待后续阶段。
