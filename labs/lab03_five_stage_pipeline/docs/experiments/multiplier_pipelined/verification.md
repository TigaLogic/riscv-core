# multiplier_pipelined（03.14）三级弹性乘法器

[RTL](../../../../../rtl/cores/rv32/pipeline5/core/mdu/multiplier_pipelined.sv) · [自检](../../../../../verification/cores/pipeline5/tb/multiplier_pipelined_tb.sv) · [综合脚本](../../../../../scripts/synthesis/pipeline5/synth_multiplier_pipelined.tcl)

## 接口与时序

op 为乘法 funct3 的低两位，0–3 依次为 MUL、MULH、MULHSU、MULHU。除法编码由后续 MDU 过滤。result 仅在 out_valid 时有意义。

| 级 | 寄存内容 |
|---|---|
| 1 | 两个操作数按有无符号统一扩展为 33 位，高低字选择 |
| 2 | 四个 17×17 有符号部分积。低半字补零，高半字带符号 |
| 3 | 部分积求和后按 op 选取高或低 32 位 |

- 上升沿 E 接受请求，E+2 沿后 out_valid 有效，E+3 沿可取走结果。输出畅通时每拍接受一笔（II=1）。
- 每级为空或下一级前进时即可前进，气泡会被填满。输出受阻时最多保存三笔并保持结果，满时同拍取走可同拍接受。
- 同步低有效复位或 flush 当拍屏蔽两侧握手，沿上取消全部在途运算。数据寄存器不复位，便于并入 DSP。

与 Lab 02 的 multiplier_dsp 相比，沿用 33 位统一符号和四部分积拆分。原模块忙时拒绝新请求，接受至结果为四个沿。新模块去掉一级求和寄存，并支持连续启动和背压。操作数先寄存，避免 EX 的前递路径直接串接 DSP。

## 验证

从仓库根目录运行：

```bash
bash scripts/simulation/pipeline5/run_multiplier_pipelined.sh
```

运行目录 build/multiplier_pipelined/run.u2a8f0D6，退出码 0。Icarus 与 XSim 2024.1.1 计数一致，multiplier_sim.wdb 非空。

- 四种运算各 10×10 组边界操作数连续输入，400 笔在 403 拍内全部返回，确认 II=1。
- 输出受阻时恰好接受三笔，首笔结果保持。
- 8,000 拍随机流量，含长阻塞、空闲、随机 flush 与复位。在途 0–3 笔时均发生过取消。
- 全程接受 3,241 笔，返回 2,714 笔，取消 527 笔，数目守恒。结果受阻 2,734 拍。每拍按独立记分板核对 in_ready、out_valid 的精确周期和结果，参考值由完整 64 位乘法得到。

### 变异检查

在临时副本中注入 9 种改动，Icarus 检出 8 种：MULHSU 按无符号处理、MULHSU 的 b 按有符号处理、交叉积不做符号扩展、高低选择未随级传递、受阻时不保持结果、气泡不合并、忽略 flush、满时不能同拍替换。

未检出的一种把交叉积之和从 35 位减为 34 位。两个交叉积之和不超过 2×65535²，小于 2³³，34 位已足够，因此行为等价。

## 综合

Vivado 2024.1.1，xc7z020clg400-1，独立综合，10 ns 时钟，端口延迟为 0。该约束严于当前 20 ns 目标，便于与 Lab 02 对照。

| 模块 | DSP48E1 | LUT | FF | CARRY4 | BRAM | WNS（10 ns） |
|---|---:|---:|---:|---:|---:|---:|
| Lab 02 multiplier_dsp（历史记录） | 4 | 137 | 201 | 30 | 0 | +6.374 ns |
| multiplier_pipelined | 4 | 76 | 37 | 12 | 0 | +3.056 ns |

操作数与部分积寄存器并入 DSP，因此 FF 较少。最差路径为 DSP 输出经求和到 result，6.937 ns。0 错误、0 严重警告，无组合环路。警告为 Synth 8-3936（裁掉 ll 的两位恒定高位）、8-7080 和 Timing 38-242（独立综合时钟源未指定）。

## 局限

尚未接入整核，未做综合后网表仿真、布局布线或板测。
