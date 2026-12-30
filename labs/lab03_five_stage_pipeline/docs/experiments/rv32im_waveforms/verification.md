# XSim 七类波形与首个失配定位（03.19）

[波形程序与检查](../../../../../software/tests/pipeline5/pipeline_waves.py) · [失配定位](../../../../../software/tests/pipeline5/locate_mismatch.py) · [观察顶层](../../../../../verification/cores/pipeline5/tb/pipeline_view.sv) · [波形脚本](../../../../../scripts/regression/pipeline5/run_rv32im_waves.sh) · [定位脚本](../../../../../scripts/regression/pipeline5/locate_first_mismatch.sh)

本步只增加验证，RTL 未改。

## 七类波形

从仓库根目录运行：

```bash
bash scripts/regression/pipeline5/run_rv32im_waves.sh
```

任务计划没有列出七类的内容，此处按流水线的主要行为划分。每类为一个短程序，由 XSim 2024.1.1 运行，退休、RAM 访问和最终存储器先与参考模型比较，再对波形数据逐拍检查。

| 类别 | 激励 | 检查 |
|---|---|---|
| [flow](flow.png) | 12 条无依赖 ADDI | 每条在 ID、EX、MEM、WB 各停一拍，连续 12 拍退休 12 条 |
| [forward](forward.png) | 8 条相邻依赖运算 | EX/MEM 与 MEM/WB 的匹配位。同一寄存器连写两次时取较新的 60，而非 30 |
| [load_use](load_use.png) | load 后隔 0 条、1 条使用 | ID 分别等待 2 拍、1 拍，随后从 MEM/WB 取值 |
| [redirect](redirect.png) | BEQ 与 JAL 各一次 | 错误路径的 store、DIV 和非法指令不进入 EX。每次重定向后空 4 个退休拍 |
| [mdu](mdu.png) | MUL、DIV 及其相关指令 | 各一次请求，第 3、19 个沿取走结果，EX 占用 4、20 拍。较老的 store 在运算期间退休 |
| [backpressure](backpressure.png) | 5 次访存，长阻塞 | 9 个请求受阻拍内地址、选通、数据不变。每次访存只使能 RAM 一次。6 个退休受阻拍内 WB 不变 |
| [stop](stop.png) | DIV 后接非法指令，再接 store 与 MUL | 故障在 MEM 时取消 EX，下一拍 stop，再下一拍记录原因。DIV 仍退休，年轻的 store 与 MUL 不发请求 |

本次运行目录 build/rv32im_waves/run.v3C41sm3，退出码 0，[检查输出](waveform_checks.txt)。每类目录含 view.wdb、waves.wcfg、waves.vcd 和图片，前三者均非空。wdb 与 wcfg 已重新打开，54 个波形对象全部载入。

表中图片由 XSim 写出的 VCD 绘制，不是 XSim 窗口截图。每拍显示该拍末上升沿采样到的值，数据为十六进制，流水槽显示指令。wdb、wcfg 不进 Git，查看时在仓库根目录运行并替换目录：

```bash
xsim -gui build/pipeline5/rv32im_waves/run.XXXXXXXX/mdu/view.wdb -view build/pipeline5/rv32im_waves/run.XXXXXXXX/mdu/waves.wcfg
```

load_use 中，load 自身在 MEM 占两拍，损失 1 拍；直接相关再损失 1 拍。若 load 紧跟另一条访存，还会在 EX 多等 1 拍，相关指令在 ID 的等待随之变长。

## 首个失配定位

RV32IM 回归（rv32im_mdu、rv32im_hazards、rv32im_random）失败后，把其输出目录交给定位脚本：

```bash
bash scripts/regression/pipeline5/locate_first_mismatch.sh build/pipeline5/rv32im_random/run.XXXXXXXX
```

1. 按仿真顺序逐程序比较，找出程序顺序上最早的差异，比较对象为退休字段、实际 RAM 访问、最终存储器和测试平台报错。
2. 给出程序、激励轮次、指令序号、PC、反汇编、首个错误字段的期望值与实际值，以及每个源寄存器最近的写者和距离。
3. 用原来的阻塞序列单独重放该程序，两个仿真器须在同一指令、同一字段得到相同差异，否则退出 1。
4. XSim 重放保留 wdb、wcfg 和 vcd，失配处加标记，并绘出此前 14 拍。

加轮次和程序序号可重放没有失配的程序，例如 `locate_first_mismatch.sh RUN_DIR 1 3`。重放由 +REPLAY_PASS 和 +REPLAY_CASE 选择，不做覆盖检查，也不输出 PASS，不能代替回归。03.18 记录的单种子覆盖不足问题由此绕开，回归的覆盖要求没有放宽。

## 定位检查

在临时副本中注入 6 种错误，用 12 个随机程序或 03.16 的程序运行回归后定位。6 种均由两个仿真器在同一时刻复现。

| 注入 | 定位结果 |
|---|---|
| 余数符号错误（随机程序、03.16 程序各一次） | 首条结果错误的 REM，字段 rd_write |
| 丢失受阻时保存的前递值 | 基址取错而意外停机的 SW，见[报告](injected_mismatch.txt)与[波形](injected_mismatch.png) |
| 前递取较老的写者 | 首条取到旧值的 ADD |
| 适配器写选通错误 | 写错字节的 SB，字段 RAM access |
| 请求未被接受即撤销 | 仅随机阻塞轮出错的 SW，由测试平台报错定位 |
| 除零时除法器不结束 | 测试平台报 MDU latency，见局限 |

丢失前递值的波形中，SW 在 EX 停留两拍，ex_a 在 790 拍为 10000，791 拍变为 0，ex_saved 始终为 0，可直接看出原因。

另把 load_to_wb 的条件去掉 memory_ready，12 个程序未出现差异，因 EX 级仍有等待保护。手工改动日志中的一个退休值后，脚本报告重放未发现差异并退出 1。

RAM 写错起初被报在下一条指令上，因为断言在 store 退休后才触发。现改为先比较 RAM 访问，取程序顺序上较早者。

## 回归

测试平台改动后重跑，均通过，拍数不变：

| 回归 | 运行目录 | 退休（四轮） |
|---|---|---:|
| RV32I | rv32i_regression/run.9oUf0znF | 1,412 |
| MDU | rv32im_mdu/run.RaaGtnMx | 2,436 |
| 混合依赖，含 riscv-tests | rv32im_hazards/run.DF2mor2o | 132,532 |
| 随机 | rv32im_random/run.yRDFUvU8 | 815,228 |

随机回归的退休、RAM 访问和最终存储器日志与 03.18 的运行逐字节相同。

## 局限

- 测试平台报错而日志尚无差异时，只能给出下一条待退休的指令，出错的可能是其后的在途指令。除零一例中报告的是 SW，出错的 DIV 在其后。
- 重放使用当前源码。回归之后改过 RTL，结果可能不同，此时脚本退出 1。
- 定位脚本不支持 03.13 的 RV32I 回归目录，RV32I 程序已包含在 rv32im_mdu 中。
- 波形为行为仿真，未做布线后仿真和板测。
