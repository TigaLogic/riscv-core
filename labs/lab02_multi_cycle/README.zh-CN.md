[English](README.md) | [简体中文](README.zh-CN.md)

# Lab 02 — RV32IM 多周期 CPU

下列命令从仓库根目录运行。`make sim CORE=multi_cycle` · `make regression CORE=multi_cycle` · [RTL](../../configs/multi_cycle/rtl.f) · [迁移验证](../../docs/verification/repository_refactoring.md)

Lab03 的[跨核 CoreMark RTL 仿真](../../reports/coremark/README.md)使用 `make coremark CORE=multi_cycle`。按 50 MHz 折算，性能组为 29.31 次迭代每秒。基准使用独立的仿真存储器配置，未上板。

单发射、顺序执行的 32 位 RISC-V CPU。同一时刻只执行一条指令，20 状态控制器分阶段复用一个 ALU，指令和数据使用独立的同步块存储器。目标 FPGA 为 PYNQ-Z2（xc7z020clg400-1）。

**当前状态：50 MHz 板级实现通过全部时序约束和 DRC，上板自检 PASS。100 MHz 时序未通过。**

- [规格](#规格)
- [架构](#架构)
- [目录](#目录)
- [快速开始](#快速开始)
- [验证](#验证)
- [实现结果](#实现结果)
- [局限](#局限)
- [文档索引](#文档索引)

## 规格

| 项目 | 内容 |
|---|---|
| 指令 | 46 种可正常提交的指令：38 种 RV32I（含 FENCE）和 8 种 M。ECALL、EBREAK 使 CPU 停止 |
| 不支持 | CSR、异常向量、中断、压缩指令、非对齐访问、缓存 |
| 复位 | 同步低有效 rst_n。复位不清除数据存储器 |
| 指令存储器 | 默认 32 KiB，基址 0x00000000 |
| 数据存储器 | 默认 32 KiB，基址 0x00010000。基址须按容量对齐 |
| 观察接口 | fault_info 首次故障，debug_info 调试状态，retire 每次提交的结果 |

| 指令类别 | 拍数 |
|---|---:|
| FENCE | 3 |
| 整数运算、存储、分支与跳转 | 5 |
| 加载 | 7 |
| 乘法 | 10 |
| 普通除法、取余 | 39 |
| 除数为零或有符号溢出 | 6 |

| Core 与 System 参数 | 默认值 | 含义 |
|---|---|---|
| RESET_PC | 0 | 复位后的 PC |
| IMEM_BASE、DMEM_BASE | 0、0x10000 | 存储器字节基址 |
| IMEM_ADDR_WIDTH、DMEM_ADDR_WIDTH | 13、13 | 字索引位数 |
| ENABLE_M | 0 | 置 1 启用 M 扩展。为 0 时 M 指令按非法指令处理 |
| ENABLE_BENCH_MMIO | 0 | 预留给基准测试，外设尚未接入 |

System 另有 IMEM_INIT_FILE 和 DMEM_INIT_FILE，用于指定存储器镜像，默认为空。

## 架构

| 层次 | 职责 |
|---|---|
| [pynq_z2_multicycle_top](../../fpga/pynq_z2/rtl/multi_cycle/pynq_z2_multicycle_top.sv) | 50 MHz 时钟、按钮复位、签名判定、看门狗和 LED |
| [rv32im_multicycle_system](../../rtl/cores/rv32/multi_cycle/top/rv32im_multicycle_system.sv) | 连接 Core 与两块存储器，转换地址 |
| [rv32im_multicycle_core](../../rtl/cores/rv32/multi_cycle/core/rv32im_multicycle_core.sv) | 译码、控制、数据通路、地址范围检查和故障记录 |
| [multicycle_mdu](../../rtl/cores/rv32/multi_cycle/core/multicycle_mdu.sv) | 4 个 DSP 的[乘法器](../../rtl/cores/rv32/multi_cycle/core/multiplier_dsp.sv)和 32 轮迭代的[除法器](../../rtl/cores/rv32/multi_cycle/core/divider_iterative.sv) |

共享包、寄存器堆、ALU、立即数生成器、PC、译码器和 LSU 位于 [rtl/common](../../rtl/common/)。[编译清单](../../configs/multi_cycle/rtl.f) 以仓库根目录为基准。

详见[架构与决策记录](docs/architecture/rv32im_multicycle_core.md)和[接口及状态表](docs/specifications/rv32im_multicycle_core.md)。

## 目录

```text
rtl/cores/rv32/multi_cycle/
configs/multi_cycle/
verification/cores/multi_cycle/
software/tests/multi_cycle/
scripts/{simulation,regression,synthesis}/multi_cycle/
fpga/pynq_z2/{rtl,constraints,scripts}/multi_cycle/
labs/lab02_multi_cycle/docs/
build/{multi_cycle,pynq_z2/multi_cycle}/
```

## 快速开始

以下命令均在仓库根目录执行。每次运行在 build/ 下创建新目录。

需要 Bash、Python 3.9+、GNU RISC-V Binutils（riscv64-unknown-elf），以及 Icarus Verilog 11.0 或 Vivado/XSim 2024.1。使用 Vivado 前先加载环境：

```bash
source /path/to/Vivado/2024.1/settings64.sh
```

运行整核集成测试和 RV32IM 回归，将 iverilog 换成 xsim 即可切换仿真器：

```bash
bash scripts/simulation/multi_cycle/run_unit_tb.sh rv32im_integration iverilog
bash scripts/regression/multi_cycle/run_rv32im_regression.sh iverilog
```

运行板级仿真，并生成 50 MHz Bitstream：

```bash
bash fpga/pynq_z2/scripts/multi_cycle/run_pynq_z2_tb.sh iverilog
bash fpga/pynq_z2/scripts/multi_cycle/run_pynq_z2_impl.sh 50
```

通过 JTAG 烧录。只配置断电即失的 PL，不写板上存储：

```bash
vivado -mode batch -source fpga/pynq_z2/scripts/single_cycle/program_pynq_z2.tcl -tclargs /path/to/pynq_z2_multicycle_top.bit
```

LED1 和 LED3 亮表示 PASS，LED2 和 LED3 亮表示 FAIL。按住 BTN0 时全灭，松开后重新自检。

## 验证

下列仿真均在 XSim 2024.1.1 和 Icarus 11.0 上通过。

| 项目 | 范围 | 命令 |
|---|---|---|
| RV32IM 逐提交对比 | 224 个程序，127,504 次提交，与独立 Python 模型一致 | run_rv32im_regression.sh |
| RV32I 定向回归 | 49 个程序，277 次提交 | run_rv32i_regression.sh |
| 模块与集成自检 | 见下表 | run_unit_tb.sh |
| 复用模块 | 寄存器堆、ALU、立即数生成器，共 2,853 项 | run_reused_units.sh |
| 板级仿真 | 45 项 LED 检查，969 次提交 | run_pynq_z2_tb.sh |

224 个程序包括 78 个定向程序、100 个随机种子和 46 个 riscv-tests 程序。默认只运行前两组。加入 riscv-tests 需要本地源码和 riscv64-unknown-elf-gcc：

```bash
bash scripts/regression/multi_cycle/run_rv32im_regression.sh xsim --suite /path/to/riscv-tests
```

模块自检的用法是 `bash scripts/simulation/multi_cycle/run_unit_tb.sh <名称> [xsim|iverilog]`：

| 类别 | 可用名称 |
|---|---|
| 接口 | control_pkg |
| 模块 | multicycle_decoder、multicycle_lsu、control_unit、datapath、multiplier_dsp、divider_iterative、multicycle_mdu |
| 存储器 | synchronous_instruction_memory、synchronous_data_memory |
| 整核 | rv32im_multicycle_core、rv32im_multicycle_core_window、rv32im_multicycle_system、rv32im_integration |

布线后网表的功能仿真和 2026-12-25 的上板自检均为 PASS。

## 实现结果

Vivado 2024.1.1，ENABLE_M=1，布局布线后结果，时间单位为 ns。

| 设计 | 时钟 | 建立余量 | 保持余量 | 结论 |
|---|---:|---:|---:|---|
| **PYNQ-Z2 板级顶层** | 50 MHz | +0.876 | +0.088 | 通过，已上板 |
| System 独立布线 | 50 MHz | +1.325 | +0.054 | 通过 |
| System 独立布线 | 100 MHz | −5.646 | +0.056 | 建立未通过 |

板级设计使用 1,506 个 LUT、664 个 FF、4 个 DSP48E1 和 16 个 RAMB36E1，DRC 无错误。

运行独立布线对比：

```bash
bash scripts/synthesis/multi_cycle/run_step14_route.sh system 50
bash scripts/synthesis/multi_cycle/run_step14_route.sh system 100
```

各次时序改动的前后对比见[实验记录索引](docs/experiments/index.md#时序演进)。

## 局限

- 板级 50 MHz 建立余量不足 1 ns，且只实现过一次。修改 RTL 或 ROM 镜像后须重新检查时序。
- 上板只在一块板上短时运行，只观察最终 PASS 签名，逐条提交轨迹仅在仿真中核对。
- riscv-tests 只运行了兼容的 46 个程序。官方架构测试套件尚未执行。

## 文档索引

以下文档为中文。

| 文档 | 内容 |
|---|---|
| [架构与决策记录](docs/architecture/rv32im_multicycle_core.md) | 数据流、设计决策及理由 |
| [Core 与 System 规范](docs/specifications/rv32im_multicycle_core.md) | 接口、状态表、存储器、MDU、故障与提交 |
| [板级顶层规范](docs/specifications/pynq_z2_multicycle_top.md) | 引脚、LED、时钟复位和 PASS 判定 |
| [板级实现与上板记录](docs/experiments/pynq_z2_multicycle_top/verification.md) | 仿真、时序、资源、烧录和 LED 结果 |
| [实验记录索引](docs/experiments/index.md) | 按开发步骤列出的全部记录和时序演进 |
