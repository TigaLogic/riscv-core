# 指令存储器（IMEM）首次实际验证记录

日期：2026-12-18  
架构版本：RV32IM Single-Cycle Architecture v0.1  
目标器件：PYNQ-Z2，xc7z020clg400-1

## 验证结果

| 验证项目 | 工具版本 | 通过 | 失败 | 状态 |
|---|---|---:|---:|---|
| 原始定向测试 TC01–TC26 | Icarus Verilog 11.0 / XSim 2024.1.1 | 26/26（各工具） | 0 | PASS |
| 新增定向测试 TC27–TC40 | Icarus Verilog 11.0 / XSim 2024.1.1 | 14/14（各工具） | 0 | PASS |
| 非法静态参数检查 | Icarus Verilog 11.0 | 3 | 0 | PASS |
| XC7Z020 独立综合 | Vivado 2024.1.1 | — | — | 器件支持缺失 |

原始 RTL 首次运行 26/26 通过。Icarus 对 `always_comb` 内常量位选择发出敏感列表扩大提示。将组合地址偏移、索引和完整偏移合法性判定改为连续赋值，保留组合读和故障输出的语义。扩展后的 Icarus 编译日志为空，XSim 编译、展开及全部行为自检通过。

| 实例 | DEPTH_WORDS | BASE_ADDR | 初始化文件 | 用例 |
|---|---:|---|---|---|
| dut | 256 | 0x00000000 | imem_test.hex | 01–15 |
| dut_small | 3 | 0x00001000 | imem_small_test.hex | 16–22 |
| dut_top | 1 | 0xFFFFFFFC | 空字符串 | 23–26 |
| dut_sparse | 5 | 0x80000004 | imem_sparse_test.hex | 27–40 |

利用 Icarus 单独编译顶层 IMEM 并覆盖参数，确认三个非法配置均在 0 ns 以预期 `$fatal` 结束。测试脚本要求非零仿真退出状态及对应的错误文本。

- [DEPTH_WORDS=0](invalid_depth.txt)
- [BASE_ADDR=1](invalid_base.txt)
- [DEPTH_WORDS=2，BASE_ADDR=0xFFFFFFFC](invalid_wrap.txt)

## 实际运行命令及产物

下面命令原本在指令存储器交接包目录执行；仓库重组后，历史波形已迁移至仓库根目录下的 `build/legacy/single_cycle/instruction_memory_initial/`。该次运行已配置 Vivado PATH，工具实际版本见原始日志。

| 命令 | 退出码 | 原始日志副本 |
|---|---:|---|
| `bash scripts/simulation/single_cycle/run_imem_tb.sh` | 0 | [编译](iverilog_compile.txt)、[仿真](iverilog_sim.txt)、[版本](iverilog_version.txt) |
| `bash scripts/simulation/single_cycle/run_imem_xsim.sh` | 0 | [编译](xvlog.txt)、[展开](xelab.txt)、[仿真](xsim.txt) |
| `bash scripts/synthesis/single_cycle/run_imem_synth.sh` | 1 | [综合失败日志](vivado_synth_failed.txt)、[器件目录检查](vivado_device_check.txt) |

两个模拟器均输出 `PASS: all 40 IMEM checks passed.`，各 40 项 PASS 标记逐项检查通过。XSim 在 40 ns 执行 `$finish`。首次 XSim 在受限环境中启动仿真失败，[首次启动日志](xsim_sandbox_attempt.txt) 已保存。使用本机权限重试，成功执行相同 RTL、测试平台和波形脚本。

## 波形

以下 build/ 路径为本地历史构建产物，完整波形可通过仿真脚本重新生成。

| 文件 | 路径 | 大小 |
|---|---|---:|
| VCD | `build/legacy/single_cycle/instruction_memory_initial/imem_tb.vcd` | 8,043 B |
| WDB | `build/legacy/single_cycle/instruction_memory_initial/xsim/run.Z5QwOeDN/imem_tb.wdb` | 28,967 B |
| WCFG | `build/legacy/single_cycle/instruction_memory_initial/xsim/run.Z5QwOeDN/imem_tb.wcfg` | 8,451 B |
| VCD 采样结果 | [vcd_samples.csv](vcd_samples.csv) | 40 条记录 |

从仓库根目录打开归档波形：

```bash
gtkwave build/legacy/single_cycle/instruction_memory_initial/imem_tb.vcd
xsim build/legacy/single_cycle/instruction_memory_initial/xsim/run.Z5QwOeDN/imem_tb.wdb -gui \
  -view build/legacy/single_cycle/instruction_memory_initial/xsim/run.Z5QwOeDN/imem_tb.wcfg
```

对 VCD 的每个 1 ns 输入激励时间点进行解析，核对全部 40 组地址、读数据、fault 与 address_valid，结果与自检日志一致。下表包含关键边界的实际波形采样值，数值字段为十六进制。

| 用例 | 时间 (ns) | 地址 | 完整 word_offset | word_index | rdata | fault |
|---|---:|---|---|---|---|---:|
| 07 | 6 | 000003FC | 000000FF | FF | 00000013 | 0 |
| 12 | 11 | 00000400 | 00000100 | 0 | 00000000 | 1 |
| 15 | 14 | 00000000 | 00000000 | 0 | 00500093 | 0 |
| 22 | 21 | 00001010 | 00000004 | 0 | 00000000 | 1 |
| 24 | 23 | FFFFFFFC | 00000000 | 0 | 00000000 | 0 |
| 26 | 25 | 00000000 | 00000001 | 1 | 00000000 | 1 |
| 31 | 30 | 8000000C | 00000002 | 2 | 00000000 | 0 |
| 35 | 34 | 80000024 | 00000008 | 0 | 00000000 | 1 |
| 40 | 39 | 80000014 | 00000004 | 4 | FEDCBA98 | 0 |

用例 12、22、35 中，截断索引均为零，但故障输出为 1，读数据为零。用例 31 证实未被稀疏初始化覆盖的合法字返回零且 fault=0。地址改变后，组合读在同一仿真时间点稳定更新，无时钟信号。

## 综合

脚本以默认 256 字深度、0 基地址及完整测试程序镜像作为综合配置，使用 `read_verilog -sv`、`read_mem`、`synth_design -mode out_of_context -part xc7z020clg400-1`。实际执行到 `synth_design` 时 Vivado 报告 `[Device 21-436] No parts matched 'xc7z020clg400-1'` 和 `[Common 17-162] Invalid option value specified for '-part'`。另外，Vivado Tcl 查询 `get_parts -quiet xc7z020clg400-1` 返回空，`get_parts -quiet xc7z*` 返回 0 个器件。

本次综合未产生有效的 DCP、LUT/FF/BRAM 用量或时序报告。已保留综合 Tcl 和 shell 脚本，待安装 Zynq-7000 设备支持后可重跑。脚本配置了成功后的资源、时序及 checkpoint 输出。异步读的具体 ROM 映射取决于综合工具和初始化内容。

## 验收及范围

- 行为验证通过，满足当前四种实例配置下的 40 项测试及三项参数检查。
- 模块端口、参数默认值、组合取指和访问故障语义符合 v0.1 架构。
- 综合与整核集成验证待完成。
- 当前目录仅有解压的交接包及本次任务产物，Git 元数据不可用。保留原有交接包路径，并从仓库根目录增加中英文入口。

指令存储器开发已完成，数据存储器等待用户评审。
