# 访存单元（LSU）实验与验证记录

日期：2026-12-18

架构：RV32IM Single-Cycle Architecture v0.1

目标 FPGA：PYNQ-Z2，xc7z020clg400-1

## 1. RTL 实现

load_store_unit 位于 rtl/common/lsu/，接收现有 ALU 的 alu_result、原始 Decoder 控制 funct3/mem_read/mem_write、rs2_data 和 DMEM 的组合读数据。直接透传有效地址，生成 Little-Endian 字节写掩码、通道对齐的写数据、载入选择和符号/零扩展结果。支持 LB、LH、LW、LBU、LHU、SB、SH、SW。

Byte 可访问任意地址，Halfword 要求地址 bit 0 为零，Word 要求低两位为零。对齐检测独立于 DMEM 返回数据及最终使能，非对齐 Store 输出零 strobe 和零写数据，非对齐 Load 输出零 load_result。外部执行门控生成最终 dmem_ren/dmem_wen，用于同时屏蔽对齐错误、越界和非法指令。现有模块接口和 RTL 均未修改。

- [RTL](../../../../../rtl/common/lsu/load_store_unit.sv)
- [设计规范和数据通路](../../specifications/load_store_unit.md)
- [Testbench](../../../../../verification/cores/single_cycle/tb/load_store_unit_tb.sv)
- [DMEM 规范](../../specifications/data_memory.md)

## 2. 功能仿真

| 命令（相对仓库根目录） | 工具版本 | 通过 | 失败 | 退出码 |
|---|---|---:|---:|---:|
| bash scripts/simulation/single_cycle/run_lsu_tb.sh | Icarus Verilog 11.0 | 950/950 | 0 | 0 |
| bash scripts/simulation/single_cycle/run_lsu_xsim.sh | Vivado XSim 2024.1.1 | 950/950 | 0 | 0 |

两种工具均于 1812 ns 结束，最终 950 条 PASS 日志完全一致。774 项为直接 LSU 自检，176 项为 88 个实际指令组合通路事务的上升沿前后检查。

| 用例编号 | 覆盖 |
|---|---|
| 0001–0768 | 6 组数据与地址边界 × 4 种原始请求组合 × 8 个 funct3 × 4 个 lane |
| 0769–0774 | 未知/高阻读数据下的对齐、Store 与 idle 独立性及合法载入恢复 |
| 0775–0780 | 使用真实 SW 指令初始化 3 个 DMEM 字 |
| 0781–0858 | 所有 12 字节的 LB/LBU、6 半字的 LH/LHU、3 字的 LW，正负偏移 |
| 0859–0894 | 四个 SB lane、两个 SH lane、SW、末地址 SB/SH 及每次 LW 回读 |
| 0895–0918 | LH、LHU、LW、SH、SW 的非对齐地址，外部门控禁止访问 |
| 0919–0934 | 低于基址、超过末字节、截断索引别名、对齐与范围同时错误、ALU 回绕及最高地址 |
| 0935–0938 | 外部禁用合法对齐 SW/LW |
| 0939–0944 | 保留 Load/Store funct3、普通 ADDI 的安全访存默认行为 |
| 0945–0950 | 全部存储字最终回读 |

测试平台通过独立数据与地址模型判断大小、对齐及扩展。组合通路实例化真实 instruction_decoder、immediate_generator、alu、load_store_unit、data_memory。DMEM 采用 DEPTH_WORDS=3、BASE_ADDR=0x1000，以覆盖重定位、非二次幂深度和别名错误；请求通过由测试平台实现的 v0.1 零延迟外部门控，实际数据存储器的上升沿写入由字节参考模型检查。Load 写回选择和 Store 无寄存器写入请求也同时检查。

### 仿真问题与修复

初次 Icarus 编译因其对 packed struct 成员的动态位索引支持不足失败。参考模型改用普通向量进行 lane 组装，再赋值给结构体。修复保持原有比较条件。

随后 Icarus 在从正常 LW 切换至非对齐 LH 时陷入零时间调度停滞，XSim 通过相同测试。对 LSU 的三个组合过程采用等价的 always @* 写法，保持默认输出与所有选择逻辑，消除 Icarus 调度问题。最终 Icarus 在无延时的原始门控连接下通过 950 项自检，随后以最终 RTL 和 Testbench 重新运行 XSim 及 Vivado 独立综合。之前的尝试日志保留于各本地 build 运行目录，最终日志作为本实验记录。

- Icarus [版本](logs/iverilog_version.txt)、[编译](logs/iverilog_compile.txt)、[仿真](logs/iverilog_sim.txt)
- XSim [编译](logs/xvlog.txt)、[展开](logs/xelab.txt)、[仿真](logs/xsim.txt)

## 3. 波形验证

实际生成的本地波形（相对仓库根目录）及文件大小如下。

| 产物 | 路径 | 字节数 |
|---|---|---:|
| VCD | `build/legacy/single_cycle/load_store_unit/iverilog/run.2WBhKFBh/load_store_unit_tb.vcd` | 176373 |
| WDB | `build/legacy/single_cycle/load_store_unit/xsim/run.kUB2rJl3/load_store_unit_tb.wdb` | 123593 |
| WCFG | `build/legacy/single_cycle/load_store_unit/xsim/run.kUB2rJl3/load_store_unit_tb.wcfg` | 9188 |

独立解析 VCD 的全部 950 个采样时刻，检查实际 LSU 端口、指令译码、ALU 地址、对齐及外部使能。Python 整数及 bytearray 模型独立根据真实指令和写事务维护 12 字节存储区，逐项验证实际读数据及写掩码，全部采样与两个仿真器的日志一致。详见 [vcd_samples.csv](vcd_samples.csv)。

部分实测扩展结果：

| 用例 | 指令 | 地址 | DMEM 读数据 | load_result |
|---|---|---|---|---|
| 0793 | LB | 00001003 | 80FF7F00 | FFFFFF80 |
| 0795 | LBU | 00001003 | 80FF7F00 | 00000080 |
| 0833 | LH | 00001002 | 80FF7F00 | FFFF80FF |
| 0835 | LHU | 00001002 | 80FF7F00 | 000080FF |

部分实测 Store 和故障门控：

| 用例 | 指令/场景 | 地址 | 写数据 | strobe | misalign | access_fault | dmem_wen |
|---|---|---|---|---|---:|---:|---:|
| 0860 | SB | 00001000 | 000000A0 | 0001 | 0 | 0 | 1 |
| 0864 | SB | 00001001 | 0000A100 | 0010 | 0 | 0 | 1 |
| 0868 | SB | 00001002 | 00A20000 | 0100 | 0 | 0 | 1 |
| 0872 | SB | 00001003 | A3000000 | 1000 | 0 | 0 | 1 |
| 0876 | SH | 00001004 | 0000CAFE | 0011 | 0 | 0 | 1 |
| 0880 | SH | 00001006 | BABE0000 | 1100 | 0 | 0 | 1 |
| 0900 | 非对齐 SH | 00001001 | 00000000 | 0000 | 1 | 0 | 0 |
| 0924 | 越界 SW | 00001010 | FFFFFFFF | 1111 | 0 | 1 | 0 |
| 0930 | 非对齐且越界 SH | 0000100D | 00000000 | 0000 | 1 | 1 | 0 |
| 0936 | 外部禁用 SW | 00001000 | FFFFFFFF | 1111 | 0 | 0 | 0 |

最终三个存储字实际回读分别为 A3A2A1A0、BABECAFE、FF003344，验证故障和禁用写入均没有污染数据。

## 4. XC7Z020 独立综合

Vivado 2024.1.1 通过 `bash scripts/synthesis/single_cycle/run_lsu_synth.sh` 对 load_store_unit 执行 out-of-context 综合，目标器件 xc7z020clg400-1，退出码 0。生成 checkpoint `build/legacy/single_cycle/load_store_unit/synth/run.nR6xBvV3/load_store_unit_synth.dcp`（22943 字节）。

| 资源 | 用量 |
|---|---:|
| Slice LUTs / Logic LUTs | 96（0.18%） |
| Distributed RAM LUTs | 0 |
| FF | 0 |
| Latch | 0 |
| BRAM | 0 |
| DSP | 0 |

组合逻辑实现字节选择、写数据对齐、符号扩展及控制。FF 和 Latch 均为零。综合无 error 或 critical warning，共 1 条 Synth 8-7080 warning，表示未满足并行综合条件。

综合后最长无约束路径从 alu_result[1] 到 dmem_wdata[24]，估计 4.213 ns（逻辑 0.372 ns、布线估计 3.841 ns），经过 1 个 LUT2 和 2 个 LUT6。独立模块没有用户时序约束，整核时序需结合 Decoder、ALU、LSU、DMEM 及写回门控的实际实现验证。

- [综合日志](logs/vivado_synth.txt)
- [资源利用率报告](logs/utilization.rpt)
- [时序报告](logs/timing_summary.rpt)
- [网表属性报告](logs/design_properties.rpt)

## 5. 结论

最终 LSU 在两种仿真器上通过全部 950 项独立和集成检查，XC7Z020 独立综合成功。建议后续开发独立 MDU（Multiply/Divide Unit），补齐 RV32M 执行数据通路。完整 Core 的状态提交、停止与故障优先级及整核时序仍待集成验证。
