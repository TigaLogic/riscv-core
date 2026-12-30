# pynq_z2_pipeline_top 实板验收（03.21）

2026-12-29（EST）。[任务表](../../../architecture/task_plan.md) · [板级规范](../../../specifications/pynq_z2_pipeline_top.md) · [03.20 实现记录](../verification.md)

**验收通过。** 用户在一块 PYNQ-Z2 上目视确认下载后、按住 BTN0、松开 BTN0 三个阶段的灯态均符合预期。结果覆盖本次 50 MHz 自检程序及按键重启，未做长时间稳定性测试。

## 配置和验收条件

PYNQ-Z2，XC7Z020，PL 输入 125 MHz，CPU 50 MHz，RV32IM，DIV_STEPS=2。下载只配置易失的 PL。下载前须确认板卡与位流，检查唯一的 JTAG 目标及器件型号。配置后核对 DONE、EOS 和 CRC 状态，再观察四个用户 LED，并用 BTN0 验证程序能重新运行。

| 操作 | 预期 LD3 至 LD0 | 用户实测 |
|---|---|---|
| 下载后稳定 | 1010，LD3 和 LD1 亮 | 1010，符合 |
| 按住 BTN0 | 0000，四灯全灭 | 0000，符合 |
| 松开 BTN0 | 1010，LD3 和 LD1 恢复 | 1010，符合 |

自检只运行约 14 µs，无需肉眼辨认瞬态 1001。稳定的 1010 表示[板级监测逻辑](../../../../../../fpga/pynq_z2/rtl/pipeline5/pynq_z2_pipeline_top.sv)判定最近一次 x31 写入为 0x600DCAFE，CPU 因 EBREAK 停机，且看门狗未超时。1100 表示失败。

## 下载前复核

- [校验结果](preflight.txt)列出本次使用的文件与 SHA-256。选用迁移后重新实现的 50 MHz 位流 `3eabe4a97997492fbc1b5adbcee06cb680eceb5046d9a5ec29ea331f031bf8e9`。与 [03.20 原版](../implementation_50MHz/bitstream.sha256)逐字节比较，仅文件头的日期、时间有 6 个字节差异，4,045,564 字节配置数据完全相同。346 项构建输入通过哈希复核。
- 复查该次 Vivado 2024.1.1 实现报告及网表日志。建立和保持余量分别为 +1.805 ns、+0.098 ns，DRC 错误和严重警告均为 0，网表上电与按键重启自检通过。本次沿用该实现，未重新综合或布线。
- 用[原板级测试脚本](../../../../../../fpga/pynq_z2/scripts/pipeline5/run_pynq_z2_tb.sh)分别重跑 [Icarus 11.0](iverilog.txt) 和 [XSim](xsim.txt)，退出码均为 0。重新生成的 ROM 与实现所用镜像一致。两者均为 20.000 ns，通过 45 项 LED 检查和 969 次退休比对。每次运行到停机为 690 拍，测试平台在下一拍观察到停机，报告 691 拍。此处的逐条比对和周期数均来自仿真。

本次工作目录为 `build/pynq_z2/pipeline5/hardware.AuV09m9N`。仿真日志分别逐字节复制自该目录下 `pynq_z2/iverilog/run.lTK8SGfb/simulation.log` 和 `pynq_z2/xsim/run.emLtE1pb/simulation.log`。XSim 目录内已检查非空的 board.wdb 和包含 12 个信号的 board.wcfg。

## JTAG 配置

确认目标板和位流后，于 22:36 EST 使用 Vivado 2024.1.1 通过 USB-JTAG 下载至 PL，未写 Flash。沿用[已有下载脚本](../../../../../../fpga/pynq_z2/scripts/single_cycle/program_pynq_z2.tcl)，仅在工作目录中的副本 program_checked.tcl 增加目标名、PART 和 SHA-256 检查。唯一目标为 Xilinx/1234-tulA，链上有 arm_dap_0 和 xc7z020_1，选中后者。位流完整哈希匹配。Vivado 退出码 0，未报告错误或警告。

[烧录日志](vivado_programming.txt)逐字节复制自工作目录的 programming.log。[器件状态摘录](device_status.txt)来自 device_before.rpt 和 device_after.rpt，仅选取器件型号、IDCODE 及配置状态字段。DONE 和 EOS 均从 0 变为 1，配置后 CRC_ERROR 与 IDCODE_ERROR 均为 0。未做配置存储器逐帧回读比对，未使用 ILA，JTAG 状态只验证配置过程。板上 CPU 自检与重启的判据为上表的用户实测灯态。
