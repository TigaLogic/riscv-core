# pynq_z2_pipeline_top 50 MHz 综合与布线（03.20）

[规范](../../specifications/pynq_z2_pipeline_top.md) · [RTL](../../../../../fpga/pynq_z2/rtl/pipeline5/pynq_z2_pipeline_top.sv) · [实现脚本](../../../../../fpga/pynq_z2/scripts/pipeline5/implement_pynq_z2.tcl) · [测试平台](../../../../../verification/cores/pipeline5/tb/pynq_z2_pipeline_top_tb.sv)

**50 MHz 通过全部时序约束，DRC 无错误或严重警告。** 建立余量 +1.805 ns，保持余量 +0.098 ns，脉宽余量 +2.000 ns。尚未上板。

本步新增板级顶层，核与存储适配器的 RTL 未改。

## 运行

从仓库根目录依次运行，第三条使用第二条生成的时钟 IP：

```bash
bash fpga/pynq_z2/scripts/pipeline5/run_pynq_z2_tb.sh iverilog
```

```bash
bash fpga/pynq_z2/scripts/pipeline5/run_pynq_z2_impl.sh 50
```

```bash
bash fpga/pynq_z2/scripts/pipeline5/run_pynq_z2_tb.sh xsim /path/to/implementation/run 20
```

实现脚本只在时序和 DRC 通过后写出 Bitstream，不会烧录。

## 仿真

自检程序与多周期核上板时相同，[镜像哈希](../../../../lab02_multi_cycle/docs/experiments/pynq_z2_multicycle_top/image.sha256)一致，共退休 323 条，覆盖 46 种指令。

| 检查 | 工具 | 结果 |
|---|---|---|
| 板级测试平台 | Icarus 11.0，时钟模型 | [45 项 LED 检查、969 次退休通过](simulation/iverilog.txt) |
| 同上 | XSim 2024.1.1，实际 Clocking Wizard | [通过，实测周期 20.000 ns](simulation/xsim.txt) |
| [布线后网表](../../../../../verification/cores/pipeline5/tb/pynq_z2_pipeline_netlist_tb.sv)功能仿真 | XSim | [上电自检及按键重启后均为 PASS](implementation_50MHz/netlist_simulation.txt) |

测试平台由多周期版本改写。逐条核对退休内容，期望值来自同一份 Python 参考模型。模型中的逐条周期属于多周期核，不参与比较，改为要求三次完整运行的总周期相同。故障、按键抖动、失锁、看门狗以及签名后紧跟 EBREAK 等检查保留。

从复位释放到停机，流水线用 690 拍，多周期核按同一计法为 1,868 拍。

## 实现结果

Vivado 2024.1.1，xc7z020clg400-1，默认策略，运行目录 build/pynq_z2/implementation/run.50MHz.tqN2msLH，退出码 0。

| 项目 | 流水线 | 多周期（历史记录） |
|---|---:|---:|
| 建立 WNS / TNS | +1.805 / 0 ns | +0.876 / 0 ns |
| 保持 WHS / THS | +0.098 / 0 ns | +0.088 / 0 ns |
| 脉宽 WPWS | +2.000 ns | +2.000 ns |
| LUT / FF / CARRY4 | 1,830 / 797 / 124 | 1,506 / 664 / 103 |
| DSP48E1 / RAMB36E1 | 4 / 16 | 4 / 16 |
| MMCM / BUFG | 1 / 2 | 1 / 2 |

- 时序共检查 2,972 个端点，布线错误为 0。无时钟、无约束内部端点、组合环和锁存环均为 0。
- [时钟交互](implementation_50MHz/clock_interaction.rpt)只有 CPU 时钟到自身一项，分类 Clean，全部受时序约束。[CDC](implementation_50MHz/cdc.rpt)只有按钮复位同步器一项 Info。
- [DRC](implementation_50MHz/drc.rpt)有 6 项 Warning：5 项为 DSP 输入、MREG、PREG 的流水建议，1 项为 PS7 缺失提示。本设计只用 PL。
- [Methodology](implementation_50MHz/methodology.rpt)有 8 项 SYNTH-15，提示未推断为字节宽写使能，字节写由每字节独立的 BRAM 实现。
- [check_timing](implementation_50MHz/checks.rpt)列出一个输入和四个输出无延迟约束，即 BTN0 和 LED，均为假路径。
- 与[独立布线](../execution_control/verification.md)相比少 387 个触发器，减少集中在 EX/MEM、MEM/WB 和写回级，对应板级未使用的退休与故障字段。BRAM 由 9 增至 16，两次使用的程序镜像和层次不同。

独立布线遗留的 9 个 rst_n 端口保持违例在板级未出现。cpu_rst_n 是片内寄存器，其保持路径已受检查。

## 前 20 条路径

[建立](implementation_50MHz/setup.rpt)前 20 条都由 cpu_rst_n 到取指 PC 存储的写使能，只是末端引脚不同。[保持](implementation_50MHz/hold.rpt)前 20 条余量为 +0.098 至 +0.153 ns。

为看到其他路径，把同一寄存器或存储器的各位合并，再各取 20 组：[建立归组](implementation_50MHz/setup_groups.rpt)、[保持归组](implementation_50MHz/hold_groups.rpt)。

| 终点（建立） | 余量 | 逻辑级数 |
|---|---:|---:|
| 取指 PC 存储 | +1.805 ns | 18 |
| IMEM 读寄存器 | +2.266 ns | 17 |
| next_pc | +2.517 ns | 18 |
| 取指保持寄存器 held | +3.049 ns | 17 |
| EX/MEM 数据 | +5.621 ns | 19 |

- 20 组的起点都是 cpu_rst_n，因为它组合参与各级有效信号。排除它后，最差路径由 MEM/WB 出发，经前递、分支比较到同一写使能，余量 +1.940 ns，17.191 ns，19 级逻辑，布线占 77%。
- 二者只差 0.135 ns，单独改复位收益很小。瓶颈仍是前递、分支到取指重定向，与 03.13、03.16 一致。
- 该路径比 10 ns 周期多出 7 ns 以上，100 MHz 需要后续优化。

## 可重复性

同一输入完整实现两次，资源、余量和归组路径相同。两次 Bitstream 的 SHA-256 不同，烧录时以[归档哈希](implementation_50MHz/bitstream.sha256)对应的运行为准。

## 局限

- 网表仿真不含延迟，时序结论来自静态时序分析。
- 结果来自默认策略。修改 RTL 或 ROM 镜像后须重新检查。
- 未上板，留待 03.21。
