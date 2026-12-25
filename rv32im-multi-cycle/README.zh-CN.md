[English](README.md) | [简体中文](README.zh-CN.md)

# Lab 02 — RV32IM 多周期 CPU

## PYNQ-Z2 — 50 MHz 板级实现

板级顶层提供 50 MHz 时钟、按钮复位、看门狗和 LED 状态。布线后建立余量 +0.876 ns，保持余量 +0.088 ns，全部约束和 DRC 通过，Bitstream 已生成。板级仿真在 XSim 和 Icarus 上通过，布线后网表的自检结果为 PASS。2026-12-25 通过 JTAG 烧录，用户确认 PASS 灯和 BTN0 重启正常。

[规范](docs/specifications/pynq_z2_multicycle_top.md) · [仿真与实现结果](docs/experiments/pynq_z2_multicycle_top/verification.md) · [自检程序](verification/programs/pynq_z2_self_test.S)

~~~bash
bash scripts/run_pynq_z2_tb.sh iverilog
bash scripts/run_pynq_z2_impl.sh 50
~~~

## D3 — 首次故障捕获解耦

Core 在首次故障前每拍预存故障信息，晚到的故障判断只驱动故障标志和原因。行为和拍数不变，224 个程序的轨迹与基线一致。System 在 50 MHz 的独立布线中通过完整时序，建立余量 +1.325 ns，保持余量 +0.054 ns。100 MHz 仍未通过，建立余量 −5.646 ns。另一项控制器授权改写因时序变差已撤回。

[修改、验证与布线对比](docs/experiments/rv32im_multicycle_system/fault_capture/verification.md)

~~~bash
bash docs/experiments/rv32im_multicycle_system/fault_capture/equivalence/run.sh
~~~

## D1 — DMEM 高位窗口比较

DMEM 范围检查改为只比较地址高位，要求基址按窗口大小对齐，未对齐的配置在综合时报错。224 个程序的提交轨迹与基线一致，拍数不变。System 建立余量在 50 MHz 由 −0.998 变为 +0.148 ns，100 MHz 由 −9.119 变为 −5.556 ns。50 MHz 另有一条 rst_n 输入保持违例（−0.145 ns），两个频点均未通过完整时序。

[修改、验证与布线对比](docs/experiments/rv32im_multicycle_system/dmem_window_check/verification.md) · [专项自检](verification/tb/rv32im_multicycle_core_window_tb.sv)

~~~bash
bash scripts/run_unit_tb.sh rv32im_multicycle_core_window xsim
bash scripts/run_unit_tb.sh rv32im_multicycle_core_window iverilog
~~~

## 时序评审 A–C — D1 前的基线

当前源码独立复跑四组布局布线，结果与提前进行的 Step 14 一致。100 MHz 下 RV32IM System 整体建立余量为 −9.119 ns，内部为 −8.327 ns。XSim 复跑的 127,504 次提交与原轨迹一致。建议先独立评估访存窗口比较。该评审未修改 RTL，后续结果见上方 D1。

[实测基线](docs/experiments/rv32im_multicycle_system/timing_abc/verification.md) · [路径排名](docs/experiments/rv32im_multicycle_system/timing_abc/critical_paths.md) · [待审方案](docs/experiments/rv32im_multicycle_system/timing_abc/plan.md)

## 提前检查 — Step 14 的 50 MHz 和 100 MHz 布线基线

Vivado 2024.1.1 对 ENABLE_M=1 的 Core 和 System 分别独立布局布线。System 在 50 和 100 MHz 时的最差建立余量为 −0.998 和 −9.119 ns。50 MHz 仍有 23 个内部建立违例端点，核心路径从 IMEM 到首次故障指令寄存器的控制端。两种频率的 System 保持与脉宽检查均通过。尚未取得时序通过频点或板测频率。

[实测结果与关键路径](docs/experiments/rv32im_multicycle_system/step14_baseline/verification.md) · [批处理脚本](scripts/run_step14_route.sh)

在多周期目录运行。省略参数会运行这四组。脚本将报告写入 build/step14_route/ 下的新目录，并为每组打印 Timing 状态。

~~~bash
bash scripts/run_step14_route.sh system 50
bash scripts/run_step14_route.sh system 100
bash scripts/run_step14_route.sh core 50
bash scripts/run_step14_route.sh core 100
~~~

## Step 12 — RV32IM 逐提交差分验证

XSim 和 Icarus 各通过 78 个定向程序、46 个兼容的 riscv-tests 程序以及 100 个随机种子。每种仿真器核对 127,504 次正常提交，其中随机程序贡献 114,783 次。两份轨迹逐字节一致，命中全部 46 种正常提交指令、20 个状态和 35 条整核可达转移。配置为 ENABLE_M=1，默认 RV32I 回归另行通过。

[参考模型](verification/reference/rv32im.py) · [监视器](verification/tb/rv32im_regression_tb.sv) · [逐拍检查](verification/assertions/rv32im_checks.svh) · [验收矩阵、外部子集与记录](docs/experiments/rv32im_regression/verification.md)

在本目录使用 Python 3.9+ 和 GNU RISC-V Binutils。默认运行定向和随机两组。复现全部 224 个程序时，额外传入本地 riscv-tests 目录并安装同前缀的 GCC。

~~~bash
bash scripts/run_rv32im_regression.sh xsim
bash scripts/run_rv32im_regression.sh iverilog
# Include the external subset
bash scripts/run_rv32im_regression.sh xsim --suite "$RISCV_TESTS"
~~~

## Step 11 — 整核接入 multicycle_mdu

默认 ENABLE_M=0 运行 RV32I，八种 M 编码均触发非法指令。Core 或 System 显式设置 ENABLE_M=1 可执行 RV32IM。XSim 与 Icarus 各通过 21 次提交、306 拍的定向程序，覆盖八种 M 指令。乘法、普通除余、特殊除余分别实测 10、39、6 拍。默认 RV32I 的 49 个程序也全部通过。10 ns 独立综合中，RV32IM System 使用 4 个 DSP48E1 和 14 个 RAMB36E1，建立余量 −10.641 ns，保持余量 +0.090 ns。

[MDU](rtl/core/multicycle_mdu.sv) · [程序](verification/programs/step11_mdu.S) · [整核自检](verification/tb/rv32im_integration_tb.sv) · [握手、时序与复现](docs/experiments/multicycle_mdu.md)

在本目录执行。程序集成测试需要 GNU RISC-V Binutils 和 Python 3。综合使用 Vivado 2024.1.1。

~~~bash
set -e
for sim in xsim iverilog; do
    bash scripts/run_unit_tb.sh multicycle_mdu "$sim"
    bash scripts/run_unit_tb.sh rv32im_integration "$sim"
    bash scripts/run_rv32i_regression.sh "$sim"
done
bash scripts/run_step07_synth.sh rv32im
~~~

## Step 10 — divider_iterative 独立除法器

DIV、DIVU、REM、REMU 在 E0 接受请求，迭代 32 拍，E33 寄存结果。除零与有符号溢出在 E0 完成。XSim 与 Icarus 各通过 400 组定向、4096 组随机和 4 次复位取消检查。Vivado 独立综合使用 302 LUT、138 FF、0 DSP，10 ns 建立余量 +5.070 ns，保持余量 −0.327 ns。此阶段 Core 配置为 RV32I。

[RTL](rtl/core/divider_iterative.sv) · [自检](verification/tb/divider_iterative_tb.sv) · [逐拍验证、综合和复现](docs/experiments/divider_iterative.md)

~~~bash
bash scripts/run_unit_tb.sh divider_iterative xsim
bash scripts/run_unit_tb.sh divider_iterative iverilog
~~~

## Step 09 — multiplier_dsp 独立乘法器

MUL、MULH、MULHSU、MULHU 在 E0 接收请求，E4 输出结果与单拍 done。XSim 和 Icarus 各通过 400 组定向、4096 组随机及四个阶段的复位取消测试。Vivado 推断 4 个 DSP48E1，10 ns 独立综合建立余量 +6.374 ns、保持余量 −0.314 ns。此阶段 Core 配置为 RV32I。

[RTL](rtl/core/multiplier_dsp.sv) · [独立自检](verification/tb/multiplier_dsp_tb.sv) · [时序、映射与复现](docs/experiments/multiplier_dsp.md)

~~~bash
bash scripts/run_unit_tb.sh multiplier_dsp xsim
bash scripts/run_unit_tb.sh multiplier_dsp iverilog
~~~

## Step 08 — RV32I 定向回归

XSim 和 Icarus 各核对 277 次提交和 49 次预期停机，覆盖全部 38 种正常提交指令和 12 种分支结果。两份轨迹一致。Python 3.9+ 参考程序按源操作数计算期望值，GNU RISC-V Binutils 生成镜像。运行以下命令复现。

[提交监视器](verification/tb/rv32i_regression_tb.sv) · [程序与参考模型](verification/programs/rv32i_regression.py) · [覆盖、故障统计与日志](docs/experiments/rv32i_regression.md)

~~~bash
bash scripts/run_rv32i_regression.sh xsim
bash scripts/run_rv32i_regression.sh iverilog
~~~

## Step 07 — RV32I 整核与同步存储系统

默认配置运行 RV32I。Core 通过字节地址访问独立的指令与数据端口。System 连接各 32 KiB 的同步 ROM 与 RAM。Step 11 通过 ENABLE_M 启用 M 运算。基准 MMIO 仍待接入。XSim 和 Icarus 运行同一份汇编，各用 129 拍提交 23 条指令，随后在 PC 0x60 以 EBREAK 停止。两个顶层的组合环检查均为零。10 ns 建立时间检查均未通过。

[Core](rtl/core/rv32im_multicycle_core.sv) · [System](rtl/top/rv32im_multicycle_system.sv) · [冒烟程序](verification/programs/step07_smoke.S) · [验收、时序与复现](docs/experiments/rv32i_integration.md)

在本架构目录执行。System 用 riscv64-unknown-elf GNU Binutils 和 Python 3 生成 RV32I/ILP32 镜像。综合使用 Vivado 2024.1。

~~~bash
set -e
for sim in iverilog xsim; do
    bash scripts/run_unit_tb.sh rv32im_multicycle_core "$sim"
    bash scripts/run_unit_tb.sh rv32im_multicycle_system "$sim"
done
bash scripts/run_step07_synth.sh
~~~

## Step 06 — 多周期控制器

控制器按 20 个逻辑状态产生控制字、故障原因和提交事件。RV32I 模式下八条 M 指令均在 ID 拒绝。XSim 与 Icarus 各验证 559 个上升沿，涵盖 38 种正常提交指令、复位、故障和单独的握手模拟。Vivado 独立综合得到 92 个 LUT、5 个触发器。10 ns 控制器独立建立与保持检查通过。Step 07 将控制器接入 RV32I Core。

[control_unit](rtl/core/control_unit.sv) · [control_unit_tb](verification/tb/control_unit_tb.sv) · [接口、复现与综合结果](docs/experiments/control_unit/verification.md)

~~~bash
bash scripts/run_unit_tb.sh control_unit xsim
bash scripts/run_unit_tb.sh control_unit iverilog
~~~

## Step 05 — 多周期数据通路

手动控制字驱动共享 ALU、PC 与中间寄存器，连接真实译码器、同步存储器和 LSU。XSim 和 Icarus 各通过 240 个上升沿的定向验证。Vivado 独立综合得到 256 个触发器和 876 个 LUT。在 10 ns 时钟及零外部延迟下，建立和保持时序均未满足。Step 06 独立验证控制器。

[datapath](rtl/core/datapath.sv) · [datapath_tb](verification/tb/datapath_tb.sv) · [接口、复现与综合报告](docs/experiments/datapath/verification.md)

~~~bash
bash scripts/run_unit_tb.sh datapath xsim
bash scripts/run_unit_tb.sh datapath iverilog
~~~

## Step 04 — 同步指令与数据存储器

IMEM 和 DMEM 默认各 32 KiB。上升沿采样本地字地址，读结果在该沿后更新，禁用时保持。DMEM 支持四通道字节写，写入沿返回旧字。XSim 和 Icarus 各通过 10 拍 IMEM 与 64 拍 DMEM 自检。Vivado 每块推断 8 个 RAMB36E1。综合后功能仿真检查全部地址和 16 种写掩码。独立综合在 10 ns 时钟和零外部延迟假设下存在保持违例。

[IMEM](rtl/memory/synchronous_instruction_memory.sv) · [DMEM](rtl/memory/synchronous_data_memory.sv) · [验证与综合](docs/experiments/memory.md)

~~~bash
bash scripts/run_unit_tb.sh synchronous_instruction_memory xsim
bash scripts/run_unit_tb.sh synchronous_data_memory xsim
bash scripts/run_unit_tb.sh synchronous_instruction_memory iverilog
bash scripts/run_unit_tb.sh synchronous_data_memory iverilog
bash scripts/run_memory_synth.sh
~~~

## Step 03 — 译码与访存

ENABLE_M 默认关闭。两种配置共用同一译码接口。LSU 在执行阶段检查当前地址，在写存储器或加载写回阶段使用已锁存的地址和数据。XSim 和 Icarus 各通过 135172 个双配置译码向量、898 项 LSU 检查和接口回归。Vivado 独立综合完成。

[multicycle_decoder](rtl/core/multicycle_decoder.sv) · [multicycle_lsu](rtl/core/multicycle_lsu.sv) · [验证与综合](docs/experiments/decode_lsu.md)

~~~bash
bash scripts/run_unit_tb.sh multicycle_decoder xsim
bash scripts/run_unit_tb.sh multicycle_lsu xsim
bash scripts/run_unit_tb.sh multicycle_decoder iverilog
bash scripts/run_unit_tb.sh multicycle_lsu iverilog
~~~

## Step 02 — 基础模块复用

两个架构共用 [common/rtl](../common/rtl/) 下的三个模块和两个编码包。XSim 和 Icarus 各通过 2853 项检查及 Step 01 接口回归。Vivado 完成三个独立模块的域外综合。Step 05 在数据通路内验证这三个模块。

[寄存器堆](docs/experiments/register_file/verification.md) · [ALU](docs/experiments/alu/verification.md) · [立即数生成器](docs/experiments/immediate_generator/verification.md) · [验证与综合记录](docs/experiments/reused_units.md)

```bash
bash scripts/run_reused_units.sh xsim
bash scripts/run_reused_units.sh iverilog
bash scripts/run_reused_units.sh synth
```

## Step 01

Step 01 冻结架构、编码和端口签名。接口自检现展开真实 Core 和 System，并展开真实 MDU。

## 架构

同一时刻仅执行一条指令。20 状态控制器按阶段复用单个 ALU，完成取指、目标地址、比较、执行及链接写回。设计周期预算为 FENCE 3 拍，普通运算、存储与控制转移 5 拍，加载 7 拍，乘法 10 拍，常规除法及取余 39 拍，特殊除余提前完成 6 拍。

Core 使用 clk 与同步低有效 rst_n，输出 32 位字节地址、imem_en 和 dmem_en，读写数据为 32 位，写使能为四个字节通道。三个打包输出分别记录首次故障、调试状态和提交沿前的事件。System 连接独立的一拍同步存储器。RESET_PC 和 IMEM_BASE 默认为零，DMEM_BASE 默认为 0x10000。两个字索引宽度默认均为 13，各 32 KiB。ENABLE_M、ENABLE_BENCH_MMIO 默认关闭，最终 RV32IM 配置显式设置 ENABLE_M=1。指令和数据镜像路径默认均为空。

[架构图与决策记录](docs/architecture/rv32im_multicycle_core.md) · [接口及状态表](docs/specifications/rv32im_multicycle_core.md)

## 复用与验证

源码清单仍引用 Lab 01 的 mdu_op_pkg 和 decode_ctrl_pkg，单元脚本沿用其测试平台和综合 Tcl。两个架构与 common/ 保持同级，清单内的路径相对本架构目录解析。接口自检通过 rtl.f 展开真实模块。

[control_pkg.sv](rtl/core/control_pkg.sv) · [multicycle_mdu.sv](rtl/core/multicycle_mdu.sv) · [rtl.f](scripts/rtl.f) · [control_pkg_tb.f](scripts/control_pkg_tb.f) · [control_pkg_tb.sv](verification/tb/control_pkg_tb.sv)

在本目录执行，使用已配置 PATH 的 Vivado 2024.1 或装有 vvp 的 Icarus Verilog。

```bash
bash scripts/run_control_pkg_tb.sh xsim
bash scripts/run_control_pkg_tb.sh iverilog
```

XSim 2024.1.1 与 Icarus 11.0 均通过配置、编码、字段布局和端口检查。每次运行在 build/control_pkg/ 下创建独立目录。[验证记录](docs/experiments/control_pkg/verification.md)

PYNQ-Z2（xc7z020clg400-1）50 MHz 上板自检已通过，100 MHz 时序未通过。
