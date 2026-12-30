[English](README.md) | [简体中文](README.zh-CN.md)

# RV32IM 单周期 CPU

下列命令从仓库根目录运行。`make sim CORE=single_cycle` · `make regression CORE=single_cycle` · [RTL](../../configs/single_cycle/rtl.f) · [迁移验证](../../docs/verification/repository_refactoring.md)

Lab03 的[跨核 CoreMark RTL 仿真](../../reports/coremark/README.md)使用 `make coremark CORE=single_cycle`。按 6.25 MHz 折算，性能组为 20.18 次迭代每秒。基准使用独立的仿真存储器配置，未上板。

## 指令存储器（IMEM）

面向 RV32IM Single-Cycle Architecture v0.1 的独立指令 ROM，目标板为 PYNQ-Z2（XC7Z020）。默认容量为 256 × 32 bit（1 KiB）。异步取指使用 32 位字节地址，输出 32 位指令，并对非对齐或越界访问置位访问故障信号。支持配置对齐的基地址、正数深度和可选的按字组织的十六进制初始化文件。未初始化的存储字为零。

- [系统架构 v0.1](docs/architecture/RV32IM_System_Architecture_v0.1.png)
- [单周期数据通路 v0.2](docs/architecture/RV32IM_Single_Cycle_Datapath_v0.2.png)
- [可编辑单周期数据通路 v0.2（SVG）](docs/architecture/RV32IM_Single_Cycle_Datapath_v0.2.svg)
- [可编辑架构图](docs/architecture/RV32IM_Architecture_v0.1.drawio)
- [RTL](../../rtl/cores/rv32/single_cycle/memory/instruction_memory.sv)
- [接口与设计规范](docs/specifications/instruction_memory.md)
- [自检式测试平台](../../verification/cores/single_cycle/tb/instruction_memory_tb.sv)
- [实际验证记录](docs/experiments/instruction_memory/verification.md)

### 运行

安装 Icarus Verilog 后，在仓库根目录运行：

```bash
bash scripts/simulation/single_cycle/run_imem_tb.sh
```

Vivado XSim 仿真与独立模块综合：

```bash
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_imem_xsim.sh
bash scripts/synthesis/single_cycle/run_imem_synth.sh
```

脚本通过自身路径定位源码。生成的波形和工具产物位于 `build/single_cycle/`，精选日志位于 `docs/experiments/instruction_memory/`。

### 当前状态

Icarus Verilog 11.0 和 XSim 2024.1.1 均通过四种存储器配置下的全部 40 项行为自检。Icarus 额外正确拒绝三种非法参数配置。已保存 VCD、WDB、WCFG 波形。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过。256 字测试镜像使用 22 个逻辑 LUT、0 个 FF、0 个 BRAM。独立组合模块无用户时序约束，WNS/TNS 为 NA，整核时序见下方 RV32IM 整核集成章节。组合读取为当前单周期架构要求。

## 程序计数器（PC）

独立的 32 位程序计数器支持参数 RESET_VECTOR（默认 0x00000000）。pc_en 为 1 时，在 clk 上升沿锁存外部选定的 next_pc。高电平同步复位 rst 优先于 pc_en。下一地址的计算与选择由外部取指数据通路负责。

- [RTL](../../rtl/common/frontend/program_counter.sv)
- [接口与设计规范](docs/specifications/program_counter.md)
- [自检式测试平台](../../verification/cores/single_cycle/tb/program_counter_tb.sv)
- [实际验证记录](docs/experiments/program_counter/verification.md)

### 运行

在仓库根目录运行：

```bash
bash scripts/simulation/single_cycle/run_pc_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_pc_xsim.sh
bash scripts/synthesis/single_cycle/run_pc_synth.sh
```

生成的波形和工具产物位于 `build/single_cycle/program_counter/`，精选日志位于 `docs/experiments/program_counter/`。

### 当前状态

Icarus Verilog 11.0 和 XSim 2024.1.1 均通过默认和重定位复位向量配置下的 33 项行为自检。已保存 VCD、WDB、WCFG 波形。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过，默认复位向量配置使用 32 个 FDRE 触发器、0 个 LUT、0 个 BRAM。独立 PC 模块未指定时钟周期和 I/O 时序约束，整核时序需在集成及实现后验证。

## 取指集成（Instruction Fetch）

Core 侧 instruction_fetch 复用程序计数器，计算 PC+4，并通过 v0.1 的字节地址、读数据及访问故障接口连接独立 instruction_memory。集成顶层提供当前 PC、指令、fetch_valid、IMEM 访问故障及 halted 状态。取指使能控制 PC 顺序更新，访问故障使取指立即无效，并在下一上升沿锁存停止状态。同步复位恢复初始 PC 并清除停止状态。

- [Core 侧取指 RTL](../../rtl/cores/rv32/single_cycle/core/instruction_fetch.sv)
- [集成顶层](../../rtl/cores/rv32/single_cycle/top/instruction_fetch_top.sv)
- [架构映射](docs/architecture/instruction_fetch.md)
- [接口与设计规范](docs/specifications/instruction_fetch.md)
- [自检式集成测试平台](../../verification/cores/single_cycle/tb/instruction_fetch_tb.sv)
- [实际验证记录](docs/experiments/instruction_fetch/verification.md)

### 运行

在仓库根目录运行：

```bash
bash scripts/simulation/single_cycle/run_fetch_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_fetch_xsim.sh
bash scripts/synthesis/single_cycle/run_fetch_synth.sh
```

生成的波形和工具产物位于 `build/single_cycle/instruction_fetch/`，精选日志位于 `docs/experiments/instruction_fetch/`。

### 当前状态

Icarus Verilog 11.0 和 XSim 2024.1.1 均通过四种 IMEM 配置和外部故障响应场景下的 314 项集成自检，覆盖默认镜像的全部 256 字。已保存 VCD、WDB、WCFG 波形。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过，默认参数及测试镜像优化后使用 19 个逻辑 LUT、31 个 FDRE 触发器、8 个 CARRY4、0 个 BRAM。整核时序需在集成及实现后验证。

## 寄存器堆（RF）

寄存器堆提供 32 个架构级 32 位整数寄存器，rs1 和 rs2 为两个独立组合读地址，rd、wb_data 和 reg_write 构成上升沿同步写端口。读取 x0 恒为零，写入 x0 被屏蔽。普通寄存器没有复位或初始化过程，由 Core 提供经过门控的写使能。存储阵列采用支持分布式 RAM 推断的 RTL 写法。

- [RTL](../../rtl/common/register_file/register_file.sv)
- [接口与设计规范](docs/specifications/register_file.md)
- [自检式测试平台](../../verification/cores/single_cycle/tb/register_file_tb.sv)
- [实际验证记录](docs/experiments/register_file/verification.md)

### 运行

在仓库根目录运行：

```bash
bash scripts/simulation/single_cycle/run_rf_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_rf_xsim.sh
bash scripts/synthesis/single_cycle/run_rf_synth.sh
```

生成的波形和工具产物位于 `build/single_cycle/register_file/`，精选日志位于 `docs/experiments/register_file/`。

### 当前状态

Icarus Verilog 11.0 和 XSim 2024.1.1 均通过 1114 项行为自检，覆盖全部有序双读地址组合。已保存 VCD、WDB、WCFG 波形。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过，使用 113 个 Slice LUT（65 个逻辑 LUT、48 个分布式 RAM LUT）、0 个 FF、0 个 BRAM。综合存储阵列采用分布式 RAM 原语实现。整核时序需在集成及实现后验证。

## 立即数生成器（ImmGen）

组合逻辑立即数生成器接收 32 位 instr 和 3 位 imm_sel，输出 32 位 imm。支持 I、S、B、U、J 五种格式的字段拼接和符号扩展。B/J 将最低位清零，U 将低 12 位清零，IMM_NONE 或未定义选择返回零。共享 imm_sel_pkg 定义 Decoder 控制编码 IMM_NONE=0、IMM_I/S/B/U/J=1/2/3/4/5。

- [RTL](../../rtl/common/immediate/immediate_generator.sv)
- [共享立即数选择编码包](../../rtl/common/packages/imm_sel_pkg.sv)
- [接口与设计规范](docs/specifications/immediate_generator.md)
- [自检式测试平台](../../verification/cores/single_cycle/tb/immediate_generator_tb.sv)
- [实际验证记录](docs/experiments/immediate_generator/verification.md)

### 运行

在仓库根目录运行：

```bash
bash scripts/simulation/single_cycle/run_immgen_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_immgen_xsim.sh
bash scripts/synthesis/single_cycle/run_immgen_synth.sh
```

生成的波形和工具产物位于 `build/single_cycle/immediate_generator/`，精选日志位于 `docs/experiments/immediate_generator/`。

### 当前状态

Icarus Verilog 11.0 和 XSim 2024.1.1 均通过全部 205 项行为自检，覆盖正负边界、立即数字段位映射、共享控制编码及未定义选择。已保存 VCD、WDB、WCFG 波形。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过，使用 32 个逻辑 LUT、0 个 FF、0 个 BRAM。独立模块无时序约束，整核时序需在集成及实现后验证。

## 算术逻辑单元（ALU）

组合逻辑 ALU 接收操作数 a、b 和 4 位 alu_op。XLEN 默认为 32，支持 ADD、SUB、AND、OR、XOR、SLL、SRL、SRA、SLT、SLTU 十种运算。算术运算保留低 XLEN 位，有符号与无符号比较采用对应数值解释，有效移位量由 XLEN 决定。Decoder 与 ALU 通过 alu_op_pkg 共享控制编码。乘除法由独立 MDU 负责。

- [RTL](../../rtl/common/alu/alu.sv)
- [共享 ALU 控制编码包](../../rtl/common/packages/alu_op_pkg.sv)
- [接口与设计规范](docs/specifications/alu.md)
- [自检式测试平台](../../verification/cores/single_cycle/tb/alu_tb.sv)
- [实际验证记录](docs/experiments/alu/verification.md)

### 运行

在仓库根目录运行：

```bash
bash scripts/simulation/single_cycle/run_alu_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_alu_xsim.sh
bash scripts/synthesis/single_cycle/run_alu_synth.sh
```

生成的波形和工具产物位于 `build/single_cycle/alu/`，精选日志位于 `docs/experiments/alu/`。

### 当前状态

Icarus Verilog 11.0 和 XSim 2024.1.1 均通过 XLEN=32、64、5、1 四种配置下的 1534 项行为自检，包括 1280 组确定种子的随机操作数。已保存 VCD、WDB、WCFG 波形。Vivado 2024.1.1 面向 xc7z020clg400-1 的 XLEN=32 独立综合通过，使用 420 个逻辑 LUT、24 个 CARRY4、0 个 FF、0 个 DSP、0 个 BRAM。综合后最大无约束路径估计为 5.135 ns，整核时序需在集成及实现后验证。

## 指令译码与控制单元（Instruction Decoder & Control Unit）

组合逻辑指令译码器接收 32 位 instr，提取 opcode、funct3、funct7、rs1、rs2、rd，支持全部 40 条 RV32I 基础指令，并沿用 ALU 与 ImmGen 控制编码。输出包含操作数及写回选择、寄存器及访存操作请求、分支及下一 PC 选择，以及 ECALL 和 EBREAK 的独立停止请求。非法编码清除所有副作用请求。FENCE 在 v0.1 有序存储架构中顺序完成。原 RV32I Decoder 将 RV32M、CSR 和 FENCE.I 视为非法编码；RV32IM 扩展译码器见下方整核集成章节。Core 的执行门控负责在状态更新前限定译码请求。

- [RTL](../../rtl/common/decoder/instruction_decoder.sv)
- [共享数据通路控制编码包](../../rtl/common/packages/decode_ctrl_pkg.sv)
- [接口与设计规范](docs/specifications/instruction_decoder.md)
- [完整控制信号表](docs/specifications/instruction_decoder_control_table.md)
- [自检式测试平台](../../verification/cores/single_cycle/tb/instruction_decoder_tb.sv)
- [实际验证记录](docs/experiments/instruction_decoder/verification.md)

### 运行

在仓库根目录运行：

```bash
bash scripts/simulation/single_cycle/run_decoder_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_decoder_xsim.sh
bash scripts/synthesis/single_cycle/run_decoder_synth.sh
```

生成的波形和工具产物位于 `build/single_cycle/instruction_decoder/`，精选日志位于 `docs/experiments/instruction_decoder/`。

### 当前状态

Icarus Verilog 11.0 和 XSim 2024.1.1 均通过 2318 项自检，覆盖全部 40 条 RV32I 基础指令以及 OP/OP-IMM 的 funct3/funct7 全组合扫描。1473 项非法或未支持编码均正确清除副作用请求。已保存 VCD、WDB、WCFG 波形。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过，使用 56 个逻辑 LUT、0 个 FF、0 个 Latch、0 个 DSP、0 个 BRAM。综合后最大无约束路径估计为 4.393 ns，整核时序及架构状态更新仍需集成验证。

## 分支比较单元（Branch Unit）

组合逻辑分支比较单元接收两个 32 位寄存器操作数及 Decoder 输出的 funct3、branch_en，支持 BEQ、BNE、BLT、BGE、BLTU、BGEU，并按指令语义执行有符号或无符号比较。保留 funct3 产生假条件。经过使能门控的 branch_taken 输出驱动下一 PC 控制。

- [RTL](../../rtl/cores/rv32/single_cycle/core/branch_unit.sv)
- [接口与设计规范](docs/specifications/branch_unit.md)
- [自检式测试平台](../../verification/cores/single_cycle/tb/branch_unit_tb.sv)
- [实际验证记录](docs/experiments/branch_unit/verification.md)

### 运行

在仓库根目录运行：

```bash
bash scripts/simulation/single_cycle/run_branch_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_branch_xsim.sh
bash scripts/synthesis/single_cycle/run_branch_synth.sh
```

生成的波形和工具产物位于 `build/single_cycle/branch_unit/`，精选日志位于 `docs/experiments/branch_unit/`。

### 当前状态

Icarus Verilog 11.0 和 XSim 2024.1.1 均通过 1040 项自检，包括 8 个 funct3 与两种使能值下全部 64 组边界操作数有序组合。已保存 VCD、WDB、WCFG 波形。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过，使用 72 个逻辑 LUT、18 个 CARRY4、0 个 FF、0 个 Latch、0 个 DSP、0 个 BRAM。综合后最大无约束路径估计为 4.769 ns。

## 下一 PC 控制（Next-PC Logic）

组合逻辑下一 PC 控制接收共享 pc_plus4、当前 PC、ImmGen 偏移、ALU 结果、next_pc_sel 和 branch_taken，选择顺序 PC+4、PC 相对的分支或 JAL 目标，或者清除 bit 0 的 JALR ALU 结果。实际跳转目标未四字节对齐时置位 target_misaligned。未跳转分支选择顺序 PC+4，无目标故障。现有独立 PC 寄存器和外部执行门控负责最终状态更新。整核数据通路将顺序取指实现中的 PC+4 同时接至写回选择器。

- [RTL](../../rtl/cores/rv32/single_cycle/core/next_pc_logic.sv)
- [接口、设计规范及取指连接关系](docs/specifications/next_pc_logic.md)
- [自检式测试平台](../../verification/cores/single_cycle/tb/next_pc_logic_tb.sv)
- [实际验证记录](docs/experiments/next_pc_logic/verification.md)

### 运行

在仓库根目录运行：

```bash
bash scripts/simulation/single_cycle/run_next_pc_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_next_pc_xsim.sh
bash scripts/synthesis/single_cycle/run_next_pc_synth.sh
```

生成的波形和工具产物位于 `build/single_cycle/next_pc_logic/`，精选日志位于 `docs/experiments/next_pc_logic/`。

### 当前状态

Icarus Verilog 11.0 和 XSim 2024.1.1 均通过 45 项自检，包括 23 项直接输入测试及连接实际 Decoder、ImmGen、ALU 和分支比较单元的 22 项指令编码测试。已保存 VCD、WDB、WCFG 波形。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过，使用 65 个逻辑 LUT、8 个 CARRY4、0 个 FF、0 个 Latch、0 个 DSP、0 个 BRAM。综合后最大无约束路径估计为 4.570 ns。整核故障门控、架构状态更新及实际时序仍需集成验证。

## 数据存储器（DMEM）

独立数据存储器默认容量为 256 × 32 bit（1 KiB），支持正数 DEPTH_WORDS 参数和四字节对齐的 BASE_ADDR 参数（默认 0x00000000）。采用字节寻址、组合读取、上升沿写入与四位 Little-Endian 字节写掩码。每个合法字节地址选择所在存储字。读使能关闭或地址非法时返回零，完整地址范围检查独立于读写使能产生 dmem_access_fault。被选中字节在上升沿更新，其余字节保持原值。存储数据在写入前未定义。LSU 提供已进行 lane 映射的写数据、写掩码、访存对齐检查和载入数据提取，执行门控提供限定后的读写使能。

- [RTL](../../rtl/cores/rv32/single_cycle/memory/data_memory.sv)
- [接口与设计规范](docs/specifications/data_memory.md)
- [自检式测试平台](../../verification/cores/single_cycle/tb/data_memory_tb.sv)
- [实际验证记录](docs/experiments/data_memory/verification.md)

### 运行

在仓库根目录运行：

```bash
bash scripts/simulation/single_cycle/run_dmem_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_dmem_xsim.sh
bash scripts/synthesis/single_cycle/run_dmem_synth.sh
```

生成的波形和工具产物位于 `build/single_cycle/data_memory/`，精选日志位于 `docs/experiments/data_memory/`。

### 当前状态

Icarus Verilog 11.0 和 XSim 2024.1.1 均通过四种配置下的 2753 项行为自检，包括所有 1060 个合法字节地址、全部 16 种写掩码、选定非法地址的全部使能组合及所有 265 个存储字最终回读。Icarus 额外正确拒绝四种非法参数配置。已保存 VCD、WDB、WCFG 波形。Vivado 2024.1.1 面向 xc7z020clg400-1 的默认参数独立综合通过，使用 179 个 Slice LUT（51 个逻辑 LUT、128 个分布式 RAM LUT）、0 个 FF、0 个 Latch、0 个 DSP、0 个 BRAM。推断的存储器由 128 个 RAMS64E 原语及相应多路选择器组成。综合后最大无约束路径估计为 3.953 ns，整核执行门控及时序需在集成及实现后验证。

## 访存单元（LSU）

组合逻辑 LSU 使用 ALU 产生的有效字节地址及 Decoder 的原始 funct3、mem_read、mem_write，支持 LB、LH、LW、LBU、LHU、SB、SH、SW。直接向 DMEM 转发有效地址，选择并扩展载入的字节或半字，按 Little-Endian 通道对齐 Store 数据及生成写掩码。半字和全字对齐检测独立于最终访存使能和读数据，非对齐 Store 清除写掩码。外部执行门控结合 misalign、DMEM 范围故障及其他整核故障/停止条件限定最终访存及寄存器写入请求。

- [RTL](../../rtl/common/lsu/load_store_unit.sv)
- [接口与设计规范](docs/specifications/load_store_unit.md)
- [自检式测试平台](../../verification/cores/single_cycle/tb/load_store_unit_tb.sv)
- [实际验证记录](docs/experiments/load_store_unit/verification.md)

### 运行

在仓库根目录运行：

```bash
bash scripts/simulation/single_cycle/run_lsu_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_lsu_xsim.sh
bash scripts/synthesis/single_cycle/run_lsu_synth.sh
```

生成的波形和工具产物位于 `build/single_cycle/load_store_unit/`，精选日志位于 `docs/experiments/load_store_unit/`。

### 当前状态

Icarus Verilog 11.0 和 XSim 2024.1.1 均通过 950 项自检，包括覆盖数据/地址边界、全部 funct3 和请求组合的 774 项 LSU 直接检查，以及连接实际 Decoder、ImmGen、ALU、LSU 和重定位三字 DMEM 的 176 项集成检查（88 个事务）。集成测试验证外部访存执行门控、合法读写、非对齐和非法写入的屏蔽及最终内存回读。已保存 VCD、WDB、WCFG 波形。Vivado 2024.1.1 面向 xc7z020clg400-1 的独立综合通过，使用 96 个逻辑 LUT、0 个 FF、0 个 Latch、0 个 DSP、0 个 BRAM。综合后最大无约束路径估计为 4.213 ns。整核状态更新、故障/停止处理及时序仍需集成验证。

## RV32I 单周期 Core 集成

当前单周期系统将独立 rv32i_core、instruction_memory 和 data_memory 实例连接。Core 复用已验证的 PC、Decoder、RF、ImmGen、ALU、Branch Unit、Next-PC Logic 和 LSU，增加操作数及写回选择，并共享单一 PC+4 加法器。统一执行门控依据取指错误、非法指令、实际跳转目标对齐及 LSU/DMEM 故障限定 PC、RF、DMEM 更新。ECALL 与 EBREAK 在发出指令的 PC 处停止。halted/fault/stop_reason 粘滞状态及寄存式 Commit Trace 通过同步复位清除，存储内容保持。此 RV32I 实现作为独立基准版本保留，RV32IM 整核见下方集成章节。

![RV32I 实际集成架构](docs/architecture/RV32I_Core_Integration_v0.1.png)

- [实际集成架构及详细数据通路](docs/architecture/rv32i_core_integration.md)
- [Core RTL](../../rtl/cores/rv32/single_cycle/core/rv32i_core.sv)
- [系统集成顶层](../../rtl/cores/rv32/single_cycle/top/rv32i_system_top.sv)
- [接口与设计规范](docs/specifications/rv32i_core.md)
- [自检式系统测试平台](../../verification/cores/single_cycle/tb/rv32i_system_top_tb.sv)
- [测试汇编程序](../../software/tests/single_cycle/rv32i_core_test.S)
- [实际验证记录](docs/experiments/rv32i_core/verification.md)

### 运行

在仓库根目录运行：

```bash
bash scripts/simulation/single_cycle/run_rv32i_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_rv32i_xsim.sh
bash scripts/regression/single_cycle/run_rv32i_regression.sh
bash scripts/synthesis/single_cycle/run_rv32i_synth.sh
bash scripts/synthesis/single_cycle/run_rv32i_synth.sh 20
```

安装 RISC-V GNU 工具链与 Python 后，可通过 `bash software/tools/single_cycle/build_rv32i_core_test.sh` 重新生成已保存的指令镜像及独立参考 trace 数据。波形及生成产物保存在 `build/single_cycle/rv32i_core/`，精选日志位于 `docs/experiments/rv32i_core/`。回归在独立构建副本中执行，保留历史模块验证证据。

### 当前状态

Icarus Verilog 11.0 和 XSim 2024.1.1 均通过 20 个场景的 232 项系统自检，覆盖全部 40 条 RV32I 基础指令（38 种正常提交和两种系统停止）、111 次动态成功提交、各分支结果、循环、访存、函数调用及故障/复位下的副作用保护。此前模块 22 次回归全部通过，已保存 VCD、WDB、WCFG 波形。

Vivado 2024.1.1 面向 xc7z020clg400-1 对填充了指令镜像的 256 字 IMEM 和位于 0x1000 的 256 字 DMEM 的 rv32i_system_top 独立综合通过。设计使用 1342 个 Slice LUT（1166 个逻辑 LUT、176 个分布式 RAM LUT）、139 个 FF、64 个 CARRY4、0 个 Latch、0 个 DSP、0 个 BRAM。LUTLP-1 和 check_timing 报告组合逻辑环路为零。初次 10 ns 分析参考周期 WNS 为 -9.631 ns。采用 20 ns（50 MHz）时钟约束重新综合后满足已指定的综合后时序约束（WNS +0.369 ns，WHS +0.283 ns），资源用量一致，关键数据路径综合估计为 19.319 ns。物理实现、板级验证及正式架构测试套件仍待执行。

## 乘除法单元（MDU）

独立组合逻辑 MDU 接收两个 32 位寄存器操作数和 3 位 RV32M funct3 运算编码，支持 MUL、MULH、MULHSU、MULHU、DIV、DIVU、REM 和 REMU。四种乘法共用符号可选的 33×33 乘法器；四种除法及取余共用逐级调整减法位宽的 32 级恢复除法器，并执行幅值转换、符号恢复及架构规定的除零/溢出结果。RV32IM 整核复用此 MDU。

- [RTL](../../rtl/cores/rv32/single_cycle/core/mdu.sv)
- [共享 MDU 运算编码包](../../rtl/common/packages/mdu_op_pkg.sv)
- [接口与设计规范](docs/specifications/mdu.md)
- [自检式测试平台](../../verification/cores/single_cycle/tb/mdu_tb.sv)
- [实际验证记录](docs/experiments/mdu/verification.md)

### 运行

在仓库根目录运行：

```bash
bash scripts/simulation/single_cycle/run_mdu_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_mdu_xsim.sh
bash scripts/synthesis/single_cycle/run_mdu_synth.sh
bash scripts/synthesis/single_cycle/run_mdu_synth.sh 125
```

生成的波形和工具产物位于 `build/single_cycle/mdu/`，精选日志位于 `docs/experiments/mdu/`。

### 当前状态

Icarus Verilog 11.0 和 XSim 2024.1.1 均通过 6181 项自检，包括 34 项定向、2048 项边界矩阵、4096 项确定种子随机测试和三项非法控制/恢复检查。已保存 VCD、WDB、WCFG 波形。Vivado 2024.1.1 面向 xc7z020clg400-1 独立综合通过，使用 1468 个逻辑 LUT、189 个 CARRY4、4 个 DSP48E1、0 个 FF、0 个 Latch、0 个 BRAM。RTL 组件统计及综合网表确认共享除法链。在原 20 ns 输入到输出组合最大延迟预算下，四种乘法的综合后路径估计为 12.269–13.369 ns，均满足预算；四种除法和取余的路径估计为 102.597–108.088 ns，均未满足预算。采用 125 ns（8 MHz）参考预算重新综合后全部已指定路径约束通过，WNS +16.912 ns、TNS 0，资源用量一致。整核综合结果见下方 RV32IM 集成章节，物理实现仍待验证。

## RV32IM 整核集成

新增独立的 rv32im_core 与 rv32im_system_top，在保留 RV32I 基准版本的基础上集成全部八条 M 指令。扩展译码器复用原译码逻辑，并通过 exec_sel 和 mdu_op 选择 MDU 执行结果。写回选择支持执行结果、Load Result 和 PC+4；LSU 和 JALR 继续使用原始 ALU Result，沿用统一执行门控、状态及寄存式 Commit Trace。除零和有符号除法溢出按架构定义正常提交。

- [整核 RTL](../../rtl/cores/rv32/single_cycle/core/rv32im_core.sv)
- [扩展译码器 RTL](../../rtl/common/decoder/rv32im_instruction_decoder.sv)
- [系统顶层 RTL](../../rtl/cores/rv32/single_cycle/top/rv32im_system_top.sv)
- [实际架构](docs/architecture/rv32im_core_integration.md)
- [设计规范](docs/specifications/rv32im_core.md)
- [扩展译码器自检式 Testbench](../../verification/cores/single_cycle/tb/rv32im_instruction_decoder_tb.sv)
- [整核自检式 Testbench](../../verification/cores/single_cycle/tb/rv32im_system_top_tb.sv)
- [混合测试程序](../../software/tests/single_cycle/rv32im_core_test.S)
- [实际验证记录及综合对比](docs/experiments/rv32im_core/verification.md)

### 运行

在仓库根目录下运行：

```bash
bash scripts/simulation/single_cycle/run_rv32im_decoder_tb.sh
bash scripts/simulation/single_cycle/run_rv32im_tb.sh
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/simulation/single_cycle/run_rv32im_decoder_xsim.sh
bash scripts/simulation/single_cycle/run_rv32im_xsim.sh
bash scripts/regression/single_cycle/run_rv32im_regression.sh
bash scripts/synthesis/single_cycle/run_rv32im_synth.sh 125 rv32i
bash scripts/synthesis/single_cycle/run_rv32im_synth.sh 125 rv32im
```

安装 RISC-V GNU 工具链和 Python 后，使用 `bash software/tools/single_cycle/build_rv32im_core_test.sh` 重新生成指令镜像和独立参考 Trace。波形和构建产物存放在 `build/single_cycle/rv32im_core/`，精选日志、VCD 采样和综合报告保存在 `docs/experiments/rv32im_core/`。

### 状态

RV32IM 整核集成在两种仿真器上分别通过 2329 项扩展译码检查和 271 项系统检查，覆盖全部 48 条 RV32I/M 指令及 19 条 M 指令动态提交；原有 26 次独立模块和 RV32I 回归运行全部通过。Vivado 2024.1.1 面向 xc7z020clg400-1 在相同 125 ns（8 MHz）约束及指令镜像下分别综合 RV32I 和 RV32IM。RV32IM 使用 2896 个 Slice LUT（其中 176 个分布式 RAM LUT）、140 个 FF、253 个 CARRY4、4 个 DSP48E1、0 个 Latch 和 0 个 BRAM。综合后 WNS +12.339 ns，关键路径估计 112.349 ns，零组合环路。PYNQ-Z2 布局布线及 Bitstream 生成见下方 FPGA 实现章节。


## 系统验证与 PYNQ-Z2 FPGA 实现

独立 FPGA Top 复用 RV32IM Core、IMEM、DMEM，使用板载 H16 输入的 125 MHz PHY 参考时钟和 Clocking Wizard。BTN0 及 LOCKED 分别经过三级复位同步，LED0/LED1/LED2/LED3 显示运行、PASS、FAIL 及时钟就绪状态。裸机汇编测试程序自检运算、分支、函数调用、访存及 M 扩展特殊情况，最终把 DMEM 0x1028 的签名加载至 x31 后执行 EBREAK。

- [FPGA Top RTL](../../fpga/pynq_z2/rtl/single_cycle/pynq_z2_top.sv)
- [板卡 XDC](../../fpga/pynq_z2/constraints/single_cycle/pynq_z2.xdc)
- [裸机自检程序](../../software/tests/single_cycle/pynq_z2_self_test.S)
- [板级自检 Testbench](../../verification/cores/single_cycle/tb/pynq_z2_top_tb.sv)
- [PYNQ-Z2 FPGA 实际架构](docs/architecture/pynq_z2_implementation.md)
- [PYNQ-Z2 顶层规范](docs/specifications/pynq_z2_top.md)
- [RV32IM 最终控制信号表](docs/specifications/rv32im_instruction_decoder_control_table.md)
- [系统验证与 FPGA 实现记录](docs/experiments/pynq_z2/verification.md)
- [PYNQ-Z2 上板操作说明](docs/experiments/pynq_z2/board_programming.md)
- [Lab 01 实际上板验证记录](docs/experiments/pynq_z2/board_validation.md)

### 运行

在仓库根目录下运行。指令镜像已随仓库保存，重新生成需要 RISC-V GNU 工具链和 Python。

```bash
bash fpga/pynq_z2/scripts/single_cycle/build_pynq_z2_self_test.sh
bash fpga/pynq_z2/scripts/single_cycle/run_pynq_z2_tb.sh iverilog
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/regression/single_cycle/run_pynq_z2_regression.sh
bash fpga/pynq_z2/scripts/single_cycle/run_pynq_z2_impl.sh 10
bash fpga/pynq_z2/scripts/single_cycle/run_pynq_z2_impl.sh 6.25
```

实现脚本输出独立运行目录。使用生成的 Clocking Wizard 实际 IP 运行 XSim 时，将该目录中的 `project/pynq_z2.gen/sources_1/ip/pynq_z2_clk_wiz` 路径及对应的 CPU 时钟周期（ns）传入 `bash fpga/pynq_z2/scripts/single_cycle/run_pynq_z2_tb.sh xsim <IP目录> <周期ns>`。Bitstream 及其他构建产物保存在 Git 忽略的 `build/pynq_z2/single_cycle/` 下。

### 状态

30 次原模块及整核回归全部通过，两个仿真器分别通过 19359 项自检。板级 Testbench 通过 27 项状态检查及 392 项参考 Trace 观测，验证实际 Clocking Wizard 100 ns 与 160 ns 时钟、PASS/FAIL Signature、复位、异常及超时。

10 MHz 初始实现完全布线后 Setup WNS 为 -12.234 ns，未通过时序。最终 6.25 MHz（160 ns）完全布线后 Setup WNS +14.480 ns、Hold WHS +0.122 ns，TNS/THS 均为零，内部未约束端点为零，DRC 无错误或 Critical Warning；使用 2760 个 Slice LUT（含 172 个 LUTRAM LUT）、97 个 FF、256 个 CARRY4、4 个 DSP48E1、0 个 BRAM 和 1 个 MMCM。最终 Bitstream 已成功生成。2026-12-20 通过 USB-JTAG 下载及配置回读验证，用户确认 LD1、LD3 点亮，BTN0 按下四灯熄灭，松开恢复。Lab 01 实际上板验证通过。
