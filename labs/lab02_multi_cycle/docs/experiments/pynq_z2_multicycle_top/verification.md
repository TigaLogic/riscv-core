# pynq_z2_multicycle_top — 50 MHz 板级实现

**50 MHz 通过全部时序约束和 DRC，上板自检 PASS。** 建立余量 +0.876 ns，保持余量 +0.088 ns，脉宽余量 +2.000 ns。

[规范](../../specifications/pynq_z2_multicycle_top.md) · [输入哈希](inputs.sha256) · [ROM 镜像哈希](image.sha256) · [Bitstream 哈希](implementation_50MHz/bitstream.sha256)

## 自检程序

[程序](../../../../../software/tests/multi_cycle/pynq_z2_self_test.S)由单周期版本迁移，DMEM 基址改为 0x10000，签名地址为 0x10028。新增在 2 的幂偏移和窗口末字写入各自地址再读回，用于发现地址线故障。

程序共 215 条指令，正常运行提交 323 次，含停机共 1,868 拍，覆盖全部 46 种可正常提交的指令。期望轨迹由独立的 [Python 参考模型](../../../../../verification/cores/multi_cycle/reference/rv32im.py)生成。

## 仿真

| 检查 | 工具 | 结果 |
|---|---|---|
| [板级测试平台](../../../../../verification/cores/multi_cycle/tb/pynq_z2_multicycle_top_tb.sv) | Icarus 11.0，50 MHz 时钟模型 | [45 项 LED 检查、969 次提交通过](simulation/iverilog.txt) |
| 同上 | XSim 2024.1.1，实际 Clocking Wizard | [通过，实测周期 20.000 ns](simulation/xsim.txt) |
| [布线后网表](../../../../../verification/cores/multi_cycle/tb/pynq_z2_multicycle_netlist_tb.sv)功能仿真 | XSim | [上电自检及按键重启后自检均为 PASS](implementation_50MHz/netlist_simulation.txt) |

板级测试平台运行三次完整自检，逐条核对周期、PC、指令、写回和存储访问。另外检查：

- 按钮抖动、运行中复位、按住按钮时时钟不停、失锁复位。
- 必须为 FAIL 的情况：程序失败分支、无签名 EBREAK、ECALL、非法指令、有签名但以 ECALL 停止、签名被覆盖、死循环超时。
- 签名写入后立即 EBREAK 仍为 PASS。

网表仿真不含延迟，时序结论来自静态时序分析。

## 实现结果

Vivado 2024.1.1，xc7z020clg400-1，默认策略。

| 项目 | 结果 |
|---|---|
| 建立 WNS / TNS | +0.876 / 0 ns，2,435 个端点 |
| 保持 WHS / THS | +0.088 / 0 ns |
| 脉宽 WPWS | +2.000 ns |
| LUT / FF / CARRY4 | 1,506 / 664 / 103 |
| DSP48E1 / RAMB36E1 | 4 / 16 |
| MMCM / BUFG | 1 / 2 |
| 布线错误、DRC Error、Critical Warning | 0 |
| 无时钟、无约束内部端点、组合环 | 0 |

- **[最差建立路径](implementation_50MHz/setup.rpt)** 从 IMEM 读端到 DMEM 写数据，18.670 ns，23 级逻辑，布线占 74%。提交输出已不再是最差端点。
- **[最差保持路径](implementation_50MHz/hold.rpt)** 从 ALUOut 到 DMEM 地址，不再是复位路径。独立布线中 rst_n 输入的保持问题在板级未出现。
- [DRC](implementation_50MHz/drc.rpt) 有五项 Warning：四项 DSP MREG 流水建议，一项 PS7 缺失提示。本设计只用 PL。
- [CDC](implementation_50MHz/cdc.rpt) 只报告按钮复位同步器一项 Info。
- [check_timing](implementation_50MHz/checks.rpt) 列出的一个输入和四个输出无延迟约束，即 BTN0 和 LED，均已设为假路径。

结果来自一次实现，建立余量不足 1 ns，修改 RTL 或 ROM 镜像后须重新检查。

## 上板验证

2026-12-25 14:14（EST）用 Vivado 2024.1.1 通过 USB-JTAG 烧录一块 PYNQ-Z2，只配置断电即失的 PL，没有写板上存储。烧录前核对 Bitstream 的 SHA-256，与[归档哈希](implementation_50MHz/bitstream.sha256)一致。

配置后读取的[器件状态](hardware_2026-12-25/device_configuration.txt)：DONE = 1，EOS = 1，CRC 错误 = 0。完整过程见[烧录日志](hardware_2026-12-25/vivado_programming.txt)。

LED 现象由用户目视确认：

| 操作 | 预期 LED3:LED0 | 用户确认 |
|---|---|---|
| 烧录后 | 1010（PASS） | LED1、LED3 亮 |
| 按住 BTN0 | 0000 | 符合 |
| 松开 BTN0 | 1010 | 符合 |

PASS 表示板上观察到 x31 写入 0x600DCAFE，随后无故障 EBREAK，且未超时。

本次没有做配置回读比对，也没有在板上抓取逐条提交轨迹，轨迹只在仿真中核对。结果来自一块板的短时运行，未覆盖温度、电压变化和长时间运行。

## 复现

在仓库根目录执行，XSim 使用实现目录中生成的时钟 IP。实现脚本只在时序和 DRC 通过后写出 Bitstream，不会烧录。

~~~bash
bash fpga/pynq_z2/scripts/multi_cycle/run_pynq_z2_tb.sh iverilog
bash fpga/pynq_z2/scripts/multi_cycle/run_pynq_z2_impl.sh 50
bash fpga/pynq_z2/scripts/multi_cycle/run_pynq_z2_tb.sh xsim /path/to/implementation/run 20
~~~

烧录沿用单周期板级脚本，只接一块板：

~~~bash
vivado -mode batch -source fpga/pynq_z2/scripts/single_cycle/program_pynq_z2.tcl -tclargs /path/to/pynq_z2_multicycle_top.bit
~~~

归档运行目录为 `build/legacy/multi_cycle/pynq_z2/implementation/run.50MHz.vgFqXBfj`，其中包含未纳入 Git 的 Bitstream 和检查点。
