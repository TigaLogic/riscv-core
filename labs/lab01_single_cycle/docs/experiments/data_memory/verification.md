# 数据存储器（DMEM）实验与验证记录

日期：2026-12-18

架构：RV32IM Single-Cycle Architecture v0.1

目标 FPGA：PYNQ-Z2，xc7z020clg400-1

## 1. RTL 实现

data_memory 位于 rtl/cores/rv32/single_cycle/memory/，默认 256 × 32 bit（1 KiB），支持 DEPTH_WORDS 和 BASE_ADDR 参数。与 v0.1 的独立 DMEM 接口一致，使用字节地址、组合读取、上升沿写入和 4 位 Little-Endian Byte Write Strobe。参数范围允许非二次幂深度、非零基址及恰好位于 32 位地址空间上界的存储区。在有效地址判断中先比较完整地址和完整偏移，再使用截断的存储字索引。

所有合法字节地址返回所在字的完整 32 位值，读使能关闭或地址越界返回零。只在合法地址、写使能有效及对应 strobe 为 1 时写入选中字节。其他字节保持原值。访问故障独立于读写使能，访存对齐、大小译码、载入符号扩展和最终执行门控由后续 LSU 与 Core 实现。存储阵列无复位或初始化。

- [RTL](../../../../../rtl/cores/rv32/single_cycle/memory/data_memory.sv)
- [设计规范](../../specifications/data_memory.md)
- [自检式 Testbench](../../../../../verification/cores/single_cycle/tb/data_memory_tb.sv)
- [v0.1 系统架构](../../architecture/RV32IM_System_Architecture_v0.1.png)

根目录、架构目录中英文 README 已增加 DMEM 入口。

## 2. 功能仿真

| 命令（相对仓库根目录） | 工具版本 | 通过 | 失败 | 退出码 |
|---|---|---:|---:|---:|
| bash scripts/simulation/single_cycle/run_dmem_tb.sh | Icarus Verilog 11.0 | 2753/2753 | 0 | 0 |
| bash scripts/simulation/single_cycle/run_dmem_xsim.sh | Vivado XSim 2024.1.1 | 2753/2753 | 0 | 0 |

两种仿真均在 2753 ns 结束，逐项 PASS 日志完全相同。Icarus 编译日志为空，XSim 编译及展开成功。测试覆盖以下四种参数配置，初始化数据全部经真实写入端口存入。

| config_id | DEPTH_WORDS | BASE_ADDR | 合法末字节地址 |
|---:|---:|---|---|
| 0 | 256 | 0x00000000 | 0x000003FF |
| 1 | 3 | 0x00001000 | 0x0000100B |
| 2 | 1 | 0xFFFFFFFC | 0xFFFFFFFF |
| 3 | 5 | 0x80000004 | 0x80000017 |

| 用例 | 覆盖 |
|---|---|
| 0001–1060 | 初始化 265 字，每个写周期检查上升沿前后、时钟高电平改变写数据及下降沿 |
| 1061–2120 | 四种配置下全部 1060 个合法字节地址的组合读取 |
| 2121–2184 | 16 种 byte strobe，包括零掩码、不连续掩码及全字掩码 |
| 2185–2228 | 全字写入、四个字节 lane、两个 halfword lane、低地址位与 strobe 独立、重定位及地址空间上界写入 |
| 2229–2248 | 合法地址的 4 种读写使能组合及每次写后读回 |
| 2249–2488 | 15 个非法地址 × 4 种读写使能组合 × 4 个时钟阶段 |
| 2489–2753 | 全部 265 个存储字最终回读，验证非法写入、禁止写入及其他非目标字节无损 |

写入参考模型按字节存储，采用 64 位地址区间检验，与 RTL 的完整 word_offset 范围比较独立。每项均检查实际读数据和 access_fault，写周期覆盖旧值、上升沿写入新值以及上升沿之间的保持行为。

Icarus 额外通过四项非法参数拒绝测试，均在时间 0 按预期 fatal 退出：

- [零深度](logs/invalid_depth.txt)
- [负深度](logs/invalid_negative_depth.txt)
- [基地址未四字节对齐](logs/invalid_base.txt)
- [存储区域超出 32 位地址空间](logs/invalid_wrap.txt)

原始功能仿真日志：

- Icarus [版本](logs/iverilog_version.txt)、[编译](logs/iverilog_compile.txt)、[仿真](logs/iverilog_sim.txt)
- XSim [编译](logs/xvlog.txt)、[展开](logs/xelab.txt)、[仿真](logs/xsim.txt)

## 3. 波形验证

实际波形已生成且非空，路径均相对仓库根目录。

| 产物 | 本地路径 | 字节数 |
|---|---|---:|
| VCD | `build/legacy/single_cycle/data_memory/iverilog/run.cLgo25wv/data_memory_tb.vcd` | 217398 |
| WDB | `build/legacy/single_cycle/data_memory/xsim/run.7vEr1Ggm/data_memory_tb.wdb` | 196412 |
| WCFG | `build/legacy/single_cycle/data_memory/xsim/run.7vEr1Ggm/data_memory_tb.wcfg` | 8094 |

独立解析 VCD，在每个自检时刻读取刺激改变前的稳定波形，对四个实例的实际读写端口进行检查。Python bytearray 参考模型根据真实上升沿、地址、写掩码和使能维护四个存储区。2753 项自检采样与两种仿真日志及独立模型完全一致，四种配置的全部 1060 个存储字节均被初始化并回读。详见 [vcd_samples.csv](vcd_samples.csv)。

部分真实采样：

| 用例 | 地址 | 写掩码 | 写数据 | 读数据 | fault |
|---|---|---|---|---|---:|
| 2186 | 00000040 | 1111 | 44332211 | 44332211 | 0 |
| 2190 | 00000040 | 0001 | 000000A0 | 443322A0 | 0 |
| 2194 | 00000041 | 0010 | 0000A100 | 4433A1A0 | 0 |
| 2198 | 00000042 | 0100 | 00A20000 | 44A2A1A0 | 0 |
| 2202 | 00000043 | 1000 | A3000000 | A3A2A1A0 | 0 |
| 2206 | 00000040 | 0011 | 0000CAFE | A3A2CAFE | 0 |
| 2210 | 00000042 | 1100 | BABE0000 | BABECAFE | 0 |
| 2222 | FFFFFFFF | 1000 | CD000000 | CD579BDD | 0 |
| 2249 | 00000400 | 1111 | DEADBEEF | 00000000 | 1 |
| 2262 | 00000400 | 1111 | DEADBEEF | 00000000 | 1 |

2249 的 ren/wen 均为 0，2262 的 ren/wen 均为 1，故障输出一致，最终回读证明越界写入没有污染存储区。

## 4. FPGA 独立综合

Vivado 2024.1.1 使用 `bash scripts/synthesis/single_cycle/run_dmem_synth.sh` 执行 data_memory 的 out-of-context 综合，参数 DEPTH_WORDS=256、BASE_ADDR=0，器件 xc7z020clg400-1，退出码 0。生成非空 checkpoint `build/legacy/single_cycle/data_memory/synth/run.dWIdd1tY/data_memory_synth.dcp`（28079 字节）。

| 资源 | 实际用量 | 利用率 |
|---|---:|---:|
| Slice LUTs | 179 | 0.34% |
| Logic LUTs | 51 | 0.10% |
| Distributed RAM LUTs | 128 | 0.74% |
| FF | 0 | 0% |
| Latch | 0 | 0% |
| BRAM | 0 | 0% |
| DSP | 0 | 0% |
| MUXF7 | 64 | — |
| MUXF8 | 32 | — |

Vivado 的 Distributed RAM Final Mapping Report 将 256 × 32 位 mem_reg 映射为 32 个 RAM256X1S。综合网表进一步展开为 128 个 RAMS64E、64 个 MUXF7、32 个 MUXF8。每个 RAMS64E 存储 64 bit，总容量 128 × 64 = 8192 bit（1 KiB）。51 个逻辑 LUT 用于地址范围、读使能/写使能和相关控制。组合读取和逐字节同步写入的 RTL 推断出 LUTRAM，BRAM 和独立触发器用量为零。

综合阶段日志为 0 error、0 critical warning、1 warning（Synth 8-7080，未满足并行综合条件）。时序报告生成阶段另有 Timing 38-493 和 38-242 两条警告，涉及独立模块未连接时钟缓冲器、未设置 HD.CLK_SRC。

综合后的最长无约束路径从 dmem_addr[18] 到 dmem_access_fault，估计 3.953 ns（逻辑 0.372 ns，布线估计 3.581 ns），包含三级 LUT。当前没有用户时序约束，WNS 为 inf、TNS 为 0。整核时钟、组合读取关键路径及实际布线后时序仍需在集成实现时验证。

- [综合日志](logs/vivado_synth.txt)
- [资源利用率报告](logs/utilization.rpt)
- [时序报告](logs/timing_summary.rpt)
- [网表属性报告](logs/design_properties.rpt)

## 5. 结论

DMEM 在两种仿真器上通过 2753 项功能自检，Icarus 拒绝四种非法参数配置，默认参数通过 XC7Z020 独立综合并推断分布式 RAM。后续建议开发 Load/Store Unit（LSU），生成字节 strobe，处理访存对齐及载入数据选择、符号扩展，并与当前 DMEM 端口连接。整核执行故障门控及实现时序仍待集成验证。
