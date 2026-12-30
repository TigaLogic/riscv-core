# 实验记录索引

各记录反映当时步骤的状态，文中的“尚未”“后续”以该步骤为准。当前状态见 [README](../../README.zh-CN.md)。

## 按开发步骤

| 步骤 | 内容 | 记录 |
|---|---|---|
| Step 01 | 接口、编码和字段布局 | [control_pkg](control_pkg/verification.md) |
| Step 02 | 复用寄存器堆、ALU、立即数生成器 | [汇总](reused_units/verification.md) · [register_file](register_file/verification.md) · [alu](alu/verification.md) · [immediate_generator](immediate_generator/verification.md) |
| Step 03 | 译码与访存 | [汇总](decode_lsu/verification.md) · [multicycle_decoder](multicycle_decoder/verification.md) · [multicycle_lsu](multicycle_lsu/verification.md) |
| Step 04 | 同步存储器 | [汇总](memory/verification.md) · [指令存储器](synchronous_instruction_memory/verification.md) · [数据存储器](synchronous_data_memory/verification.md) |
| Step 05 | 数据通路 | [datapath](datapath/verification.md) |
| Step 06 | 控制器 | [control_unit](control_unit/verification.md) |
| Step 07 | RV32I 整核集成 | [rv32i_integration](rv32i_integration/verification.md) |
| Step 08 | RV32I 定向回归 | [rv32i_regression](rv32i_regression/verification.md) |
| Step 09 | 乘法器 | [multiplier_dsp](multiplier_dsp/verification.md) |
| Step 10 | 除法器 | [divider_iterative](divider_iterative/verification.md) |
| Step 11 | 整核接入 MDU | [multicycle_mdu](multicycle_mdu/verification.md) |
| Step 12 | RV32IM 逐提交对比 | [rv32im_regression](rv32im_regression/verification.md) |
| Step 14（提前执行） | 50 / 100 MHz 布线基线 | [step14_baseline](rv32im_multicycle_system/step14_baseline/verification.md) |
| 时序评审 A–C | 基线复测、路径分析和优化方案 | [基线](rv32im_multicycle_system/timing_abc/verification.md) · [分析](rv32im_multicycle_system/timing_abc/analysis.md) · [路径排名](rv32im_multicycle_system/timing_abc/critical_paths.md) · [方案](rv32im_multicycle_system/timing_abc/plan.md) |
| D1 | DMEM 高位窗口比较 | [dmem_window_check](rv32im_multicycle_system/dmem_window_check/verification.md) |
| D3 | 首次故障捕获解耦 | [fault_capture](rv32im_multicycle_system/fault_capture/verification.md) |
| 板级 | PYNQ-Z2 50 MHz 实现与上板 | [pynq_z2_multicycle_top](pynq_z2_multicycle_top/verification.md) |

## 时序演进

RV32IM System 独立布局布线后的整体余量，单位 ns。

| 版本 | 50 MHz 建立 | 50 MHz 保持 | 100 MHz 建立 |
|---|---:|---:|---:|
| 基线 | −0.998 | +0.040 | −9.119 |
| D1 | +0.148 | −0.145 | −5.556 |
| D3 | +1.325 | +0.054 | −5.646 |

板级顶层在 50 MHz 的建立余量为 +0.876 ns，保持余量为 +0.088 ns。

## 优化候选的状态

候选项定义见[方案](rv32im_multicycle_system/timing_abc/plan.md)。

| 候选 | 状态 |
|---|---|
| D1 DMEM 窗口比较 | 已采纳 |
| D2 分离保存地址与实时地址检查 | 未实施。针对板级当前最差路径，即 IMEM 到 DMEM 写数据 |
| D3 首次故障捕获 | 捕获解耦已采纳，控制器授权改写因时序变差撤回 |
| D4 ALU 选择与分支授权 | 未实施 |
| D5 物理实验 | 未实施 |
