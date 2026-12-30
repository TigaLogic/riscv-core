# RV32IM Multi-Cycle CPU — 架构与决策记录

## 单条指令的数据流

```text
rv32im_multicycle_system
  ├─ rv32im_multicycle_core
  │   ├─ IR → multicycle_decoder → decoded_t → control_unit
  │   │                                        ↓ ctrl_t   ↑ flags
  │   ├─ datapath: PC / InstrPC / IR / RF / A / B / ALU / ALUOut / LSU / MDR
  │   │                                 ↓ A,B                     ↑ MDUResult
  │   ├─ [ENABLE_M] multicycle_mdu → multiplier_dsp | divider_iterative ──────┘
  │   └─ range checks / fault_info / debug_info / retire
  ├─ fetch byte address → local word index → synchronous_instruction_memory → IR
  └─ data byte address  → local word index → synchronous_data_memory → MDR
```

图中 IR、MDR 由 Core 内部数据通路在请求后一拍捕获。板级封装在 System 外部产生 CPU 时钟和复位，观察提交与停止原因。[状态、接口和时序规范](../specifications/rv32im_multicycle_core.md)

## 决策记录

Step 00 经用户确认。以下决策适用于 Lab 02，Lab 01 保持独立。

| 决策 | 理由与验证影响 |
|---|---|
| 共用 [rtl/common](../../../../rtl/common) | Step 02 经用户确认，三个模块和 alu_op_pkg、imm_sel_pkg 由两套架构直接引用。RF、ALU、立即数生成器按原端口复用，PC 同步高有效复位接 !rst_n。旧译码控制在适配层转换，LSU 的地址、B 和原始读字按阶段选择。 |
| 采用独立的 32 KiB 指令和数据窗口 | 旧板测 0x1000 落入扩容后的代码窗口。迁移 Lab 02 程序、参考模型与签名地址至 0x10000、0x10028，重算越界预期。 |
| 复用主 ALU 比较与地址计算 | 分支目标先保存再比较。取指、Load 均保留独立捕获周期。普通 FENCE 在 ID 提交。 |
| 先 RV32I，再开启 M | 同一 Core 显式配置 ENABLE_M。独立 DSP 乘法与恢复除法使用阻塞握手。Step 11 实测乘法、普通除余、特殊除余分别为 10/39/6 拍。 |
| 故障与提交分离 | ECALL/EBREAK 锁存不同原因。专用板测沿用 x31 签名及预期 EBREAK，按提交观察并重新估算超时。通用程序可自由使用 x31。 |
| PYNQ-Z2，xc7z020clg400-1 | 以实际工程为准。125 MHz 输入接 Clocking Wizard，按钮与失锁异步断言、各自同步释放。50 MHz 已完成实现和上板，100 MHz 未通过。 |
| 基准 MMIO 默认禁用 | 仓库未发现现成 CoreMark port。留到基准阶段评审寄存器方向、启动镜像和计数边界。 |

Step 01 将故障、调试和提交信号分别打包为 fault_t、debug_t、retire_t。保留计划的字段名、宽度和采样语义。为避免与单周期源码同名，多周期译码器、存储器和 MDU 使用独立模块名。Step 11 已移除最后一份验证占位声明，接口自检与综合共用 configs/multi_cycle/rtl.f 中的模块定义。

## Step 07 — 整核连接

[Core](../../../../rtl/cores/rv32/multi_cycle/core/rv32im_multicycle_core.sv) 负责译码、控制、数据通路、地址范围判定（取指用 33 位比较，DMEM 比较对齐窗口的高位）、首次故障记录和提交序号。[System](../../../../rtl/cores/rv32/multi_cycle/top/rv32im_multicycle_system.sv) 连接两块独立存储器，将通过检查的字节地址减基址后转换成本地字索引。Step 07 采用 RV32I 配置。

综合检查发现组合环后，将访存授权从全局故障判断中分离。EX_MEM 用实时加法结果检查对齐与范围。请求拍只根据已注册的状态、复位和保存地址的权限发放总线许可。MDR 捕获仅取决于复位和读捕获状态。地址合法性判断独立于访存许可。[验收与组合环检查](../experiments/rv32i_integration/verification.md)

## Step 09 — multiplier_dsp

[独立乘法器](../../../../rtl/cores/rv32/multi_cycle/core/multiplier_dsp.sv) 复用 mdu_op_pkg 的低四种操作编码，四个部分积分别映射至 DSP48E1。[握手、映射与验证](../experiments/multiplier_dsp/verification.md)

## Step 10 — divider_iterative

[独立除法器](../../../../rtl/cores/rv32/multi_cycle/core/divider_iterative.sv) 接收 op[2]=1 的请求，复用同一条无符号恢复除法数据通路。32 轮迭代后，结果级按商余选择与符号位修正。除零和有符号溢出走 E0 直接完成路径。[验证与综合](../experiments/divider_iterative/verification.md)

## Step 11 — multicycle_mdu 整核连接

ENABLE_M=1 时，[multicycle_mdu](../../../../rtl/cores/rv32/multi_cycle/core/multicycle_mdu.sv) 按锁存的选择位转发已有执行单元的寄存完成信号。控制器在 WAIT 的最后一个上升沿写入 MDUResult，下一拍 WB_MDU 单次提交。乘法等待 5 拍，普通除余等待 34 拍，特殊除余等待 1 拍。ENABLE_M=0 保留 RV32I 非法指令处理，并在生成时裁去两个执行单元。[逐拍检查与资源](../experiments/multicycle_mdu/verification.md)

## 时序优化 — D1 与 D3

D1 将 DMEM 范围检查改为比较地址高位，要求基址按窗口大小对齐。D3 在首次故障前每拍预存故障信息，晚到的故障判断只驱动故障标志和原因。两项均不改变提交轨迹和拍数。[D1 对比](../experiments/rv32im_multicycle_system/dmem_window_check/verification.md) · [D3 对比](../experiments/rv32im_multicycle_system/fault_capture/verification.md)

## 板级顶层

[pynq_z2_multicycle_top](../../../../fpga/pynq_z2/rtl/multi_cycle/pynq_z2_multicycle_top.sv) 在 System 外提供时钟、复位和 LED 判定。按钮只复位 CPU，不复位 MMCM。[规范](../specifications/pynq_z2_multicycle_top.md) · [实现与上板记录](../experiments/pynq_z2_multicycle_top/verification.md)
