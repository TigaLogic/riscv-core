# RV32 工程架构与迁移说明

> 本文记录首次双核迁移的历史方案。当前开发顺序、Lab03 接入和独立生产核规则以[仓库架构](../architecture/repository_architecture.md)为准。

## 起点和范围

基于 `0888c1dbb5659aab1a58d52eadf3ece225b89b72`，原分支 main，审计时没有 Git 标签。原工作树包括两个已提交的核、两个根 README 的流水线修改和 165 个未跟踪的流水线文件。各架构另有本地 build，含 Vivado 工程、检查点、波形、镜像、日志和位流。工作区的 AGENTS.md 是本地忽略文件，其中微架构进度早于 Lab 02。本次采用用户指定的 RV32 路线。原树没有根 Makefile、CoreMark 运行结果或可继承的项目 LICENSE，授权条款待权利人指定。

## 路径映射

| 原路径 | 主存放位置 | 迁移规则 |
|---|---|---|
| common/rtl 和两个核中可复用的模块 | [rtl/common](../../rtl/common/) | 按包、功能和读写时序归类 |
| rv32im-{single,multi}-cycle/rtl | [rtl/cores/rv32](../../rtl/cores/rv32/) | 保留 core、memory、top 层次，公共模块和板级顶层独立存放 |
| 两核 verification | [verification/cores](../../verification/cores/) | TB、断言、数据、参考模型与契约 |
| verification/programs | [software/tests](../../software/tests/) | 各核汇编、镜像、期望值、参考程序与生成器，Lab 02 Python 从 verification/cores/multi_cycle/reference 导入验证模型 |
| constraints、板级顶层、实现和烧录 Tcl | [fpga/pynq_z2](../../fpga/pynq_z2/) | 各核独立 rtl、constraints、scripts。时钟 IP 由 Tcl 按需生成 |
| 各架构 docs | [Lab 01](../../labs/lab01_single_cycle/README.zh-CN.md)、[Lab 02](../../labs/lab02_multi_cycle/README.zh-CN.md) 的 docs | 保留 architecture、specifications、experiments 及其原始相对层次 |
| scripts/rtl.f、Lab 01 Tcl 内嵌列表 | [configs](../../configs/) 下各核的 rtl.f 和 core.sh | 以仓库根目录解析路径，包在消费者之前。Lab 01 额外的 RV32I 对照文件由综合 Tcl 引入 |
| 两核 scripts | [仿真](../../scripts/simulation/)、[回归](../../scripts/regression/)、[综合与布线](../../scripts/synthesis/) | 功能目录下按核划分。板级流程在 fpga/pynq_z2/scripts，程序构建在 software/tools |
| 两核 README 和 README.zh-CN | labs/lab01_single_cycle、labs/lab02_multi_cycle | 每个实验的双语手册直接索引源码、接口与验证记录 |
| 两核 build | build/legacy/single_cycle、build/legacy/multi_cycle | 归档原有本地产物，生成工程内部可能含历史绝对路径。新构建应从源码运行 |
| rv32im-pipeline | 原工作区路径 | 独立保留未跟踪输入。见 [Lab 03 接入条件](../../labs/lab03_five_stage_pipeline/docs/import/README.zh-CN.md) |

根 Make 入口直接读取正式目录，按编译清单选择源文件。Bash 以脚本位置定位仓库根目录，Vivado Tcl 通过 info script 定位输入。Lab 01 和 Lab 02 的旧目录及 common/rtl 兼容链接已移除。仿真器所需的镜像和期望值会复制到运行目录，保留测试平台原有的相对读取路径。波形与报告按核隔离，精选记录另存入 Lab 文档。未跟踪的流水线工作区沿用自己的脚本入口，仅调整对外路径。

## 职责与开发顺序

| 版本 | Lab | 负责的集成 |
|---|---|---|
| single_cycle | 01 | PC、单周期控制、组合 MDU、异步读存储器、整核和系统封装 |
| multi_cycle | 02 | FSM、中间寄存器、同步存储器、可变延迟 MDU 和提交控制 |
| pipeline5 | 03 | IF/ID/EX/MEM/WB、流水寄存器、旁路、冒险、冲刷和阻塞 MDU |
| embedded | 04–08 | 依次接入 CSR/陷阱/中断、特权与 PMP、指令与取指扩展、缓存/TCM、总线和访存顺序 |
| high_performance | 09–10 | 预测、非阻塞执行、记分牌、完成跟踪、写回仲裁与顺序退休 |
| production | 11 | 封装已有高性能核，提供配置、标准接口、复位、调试和性能观测，完成 RTOS 验收。内部工程里程碑 |

后续实验按依赖顺序推进。首次有可运行实现时再添加对应的 rtl/cores/rv32、verification/cores、configs 和 labs 内容。无 RV64 兼容层。调试、缓存和计数器等按实际复用需求新增。新模块先写接口、时序约定和独立自检，再接入源清单和回归。

## 接入与版本边界

每个实现核使用一个独立的 core.sh 和 rtl.f。Lab 03 在 Lab 02 的 RV32IM 语义和参考模型之上验证五级流水线。Lab 04 需要精确的提交边界，Lab 05 依赖陷阱入口，Lab 06 需先约定异常 PC 与取指宽度。Lab 07 固定存储器请求和取消规则后，Lab 08 可接入总线。Lab 09 依赖取指重定向契约，Lab 10 依赖预测恢复与顺序退休协议，Lab 11 以稳定调试和中断接口开展 RTOS 验证。各阶段状态以[路线图](../../README.zh-CN.md)为准。

## 公共 RTL 复用矩阵

| 模块 | Lab 01 | Lab 02 | 接口约束 |
|---|---|---|---|
| alu_op_pkg、imm_sel_pkg、ALU、立即数生成器、寄存器堆 | 直接使用 | datapath 使用 | 组合运算和异步读，寄存器堆在时钟边沿写入，x0 恒零 |
| decode_ctrl_pkg、mdu_op_pkg、两级指令译码、load_store_unit | 整核 | multicycle_decoder、multicycle_lsu 和 MDU 复用相关定义 | 组合译码、字节通道与扩展。核自行决定访存和写回时刻 |
| program_counter | 取指 | datapath | 上升沿同步复位优先于使能 |
| synchronous_instruction_memory、synchronous_data_memory | 异步读模块独立 | 同步读存储器 | 默认 AW 依赖 Lab 02 的 control_pkg，必须先编译该包。现有流水线工作区也引用同步模型 |
| 分支比较、下一 PC | branch_unit、next_pc_logic | datapath 与控制单元 | 既有流水线工作区也引用 Lab 01 的分支逻辑，待接口复核 |
| 乘除法 | 组合 mdu | multiplier_dsp、divider_iterative、multicycle_mdu | 结果保持、取消与时延不同，分别验证 |

依赖方向为板级封装 → 系统 → 核与存储器 → 功能单元 → 包。控制器、故障捕获和核状态编码按核隔离。板级时钟、复位同步、签名/LED 和管脚约束由 FPGA 层持有。新核依赖公共模块时核对复位、读写冲突、握手与停顿行为，避免跨核反向引用。独立测试暂保留原 Lab TB 名称。

## 构建与证据

在仓库根目录执行下列命令。两个核都支持 sim、regression、synth 和 impl。

```bash
make sim CORE=single_cycle
make regression CORE=multi_cycle SUITE=/path/to/riscv-tests
make synth CORE=multi_cycle
make impl CORE=single_cycle
```

详见 [Makefile](../../Makefile)、[入口](../../scripts/regression/run.sh)、[单周期配置](../../configs/single_cycle/core.sh) 和 [多周期配置](../../configs/multi_cycle/core.sh)。仿真器可选 iverilog 或 xsim。板级行为仿真使用 Icarus 时钟模型。Lab 02 可传 SUITE 指向已有 riscv-tests。系统和板级顶层、频率及回归单元由 core.sh 选择。无额外 RTL include，Lab 02 回归断言目录为 verification/assertions。

- Lab 01 使用 rv32im_core_test.hex，256 字 IMEM，测试系统 DMEM 256 字、基址 0x1000。综合参考 125 ns。板级使用 pynq_z2_self_test.hex，6.25 MHz。
- Lab 02 综合运行 RV32IM smoke 测试镜像，默认 IMEM 和 DMEM 各 8192 字，基址 0 和 0x10000。回归以 Python 参考模型逐提交比较。板级从 pynq_z2_self_test.S 生成镜像并打开 M，50 MHz。
- 实际板卡 PYNQ-Z2，xc7z020clg400-1，125 MHz 输入。Vivado 2024.1 系列。impl 执行布线、时序与 DRC 门限检查并生成位流，Lab 02 另做网表仿真。板卡烧录按 Lab 的独立步骤执行。
- 运行目录记录 config.txt、console.txt、inputs.sha256 和 artifacts.sha256。inputs.sha256 以仓库根目录为基准，artifacts.sha256 以本次输出目录为基准。保留发布证据时记录基线提交、实际输入哈希、工具版本、器件、时钟、程序和报告。历史原始日志和 SHA 清单描述当时输入。[本次验证](../verification/repository_refactoring.md) 独立归档。

## Git 策略

在 refactor/repository-architecture 审核此次迁移。按 Lab 01–10 使用 v0.1.0-lab01 至 v0.10.0-lab10，Lab 11 候选为 v1.0.0。打标签前核实提交、工具、测试、时序、上板记录与产物哈希。历史实验随所属 Lab 保留，缓存和本地生成物留在被忽略的 build 中。
