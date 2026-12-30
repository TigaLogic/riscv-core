# rv32im_multicycle_core 与 rv32im_multicycle_system — Step 07

RV32I 固定延迟集成的冒烟测试通过。Vivado 对两个顶层完成独立综合，组合环检查通过。**两个顶层的 10 ns 建立时序均未通过，Core 还存在保持违例。**

## 复现

在多周期架构目录运行，使用 XSim 2024.1.1、Icarus Verilog 11.0、GNU riscv64-unknown-elf Binutils、Python 3 和 Vivado 2024.1.1。

~~~bash
set -e
for sim in xsim iverilog; do
    for unit in control_pkg control_unit datapath multicycle_decoder multicycle_lsu \
        synchronous_instruction_memory synchronous_data_memory \
        rv32im_multicycle_core rv32im_multicycle_system; do
        bash scripts/simulation/multi_cycle/run_unit_tb.sh "$unit" "$sim"
    done
done
bash scripts/synthesis/multi_cycle/run_step07_synth.sh
~~~

[构建脚本](../../../../../software/tools/multi_cycle/build_step07_smoke.sh) 以 RV32I/ILP32 汇编[冒烟程序](../../../../../software/tests/multi_cycle/step07_smoke.S)，关闭链接松弛，按小端生成两份 8192 字的初始化文件。仿真日志位于 build/模块名/仿真器/run.*/。本次综合输出在 build/legacy/multi_cycle/step07_smoke/run.wC0aTC2d/synth/，包括 vivado.log、两个 DCP 和各顶层的 utilization、hierarchy、timing、loops 报告。每次运行创建独立目录。

## 自检结果

两种仿真器各通过上述九项，18 次运行退出码均为 0，日志均含对应 PASS。调整测试时钟和副作用检查后又重跑两个顶层，两种仿真器均通过。

- [System 自检](../../../../../verification/cores/multi_cycle/tb/rv32im_multicycle_system_tb.sv) 在上升沿寄存器更新前核对提交顺序、指令、原 PC、下一 PC、写回和访存掩码。14 条普通指令各 5 拍、8 条加载各 7 拍、1 条 FENCE 用 3 拍，合计 23 次提交、129 拍。随后 PC 0x60 的 EBREAK 用 3 拍停机，保存有效指令 0x00100073，随后 4 拍无新提交或总线请求。
- 覆盖 LUI、AUIPC、ADD、ADDI、x0、BEQ 不跳、BNE 跳转、JAL、JALR 清除目标最低位，以及全部宽度的加载和存储。SW、SB、SH 合并读回 0x10040301。末字 0x89abcd80 的最高地址 0x17fff 对应 0x89，初次自检误取最低字节 0x80，已按小端布局修正期望值。
- [Core 自检](../../../../../verification/cores/multi_cycle/tb/rv32im_multicycle_core_tb.sv) 检查禁用 M、加载与存储的对齐和越界、JALR 目标错位、合法跳转提交后取指越界，以及合法写之后的非法写。高地址窗口覆盖 0xfffffff0 至 0xffffffff，检查末字与末字节可访问及地址零无别名。另在存储与加载写回时施加同步复位，检查请求、写使能、提交及 MDU 启动信号。
- 默认 IMEM 为 0x00000000 至 0x00007fff，DMEM 为 0x00010000 至 0x00017fff。两个同步读端口延迟均为一拍。当前集成范围为 RV32I，M 指令触发非法指令故障，基准 MMIO 未接入。[Step 08](../rv32i_regression/verification.md) 补充定向回归，完整 RV32IM 随机差分安排在 Step 12。

## 综合与故障定位

初次综合时，两个顶层各报一处 LUTLP-1。全局故障信号控制数据请求，请求又影响 LSU 地址选择，对齐结果反馈至故障判断。[控制器](../../../../../rtl/cores/rv32/multi_cycle/core/control_unit.sv) 现按复位、请求状态和保存地址权限产生数据请求，按读捕获状态和复位控制 MDR。EX_MEM 仍检查实时有效地址的对齐和范围。两份最终 LUTLP-1 报告均为零违规，未豁免路径。

早期读入的镜像在关闭 Core 设计时丢失。[综合脚本](../../../../../scripts/synthesis/multi_cycle/synth_rv32i.tcl) 在综合 System 前加载独立镜像副本。最终日志确认读取初始化文件，无 ERROR 或 CRITICAL WARNING。

Vivado 对 xc7z020clg400-1 执行域外综合，时钟周期 10 ns，输入和输出延迟均设为 0 ns。LUT 总数包含 LUTRAM，时序单位为 ns。

| 顶层 | LUT | LUTRAM | FF | CARRY4 | RAMB36E1 | DSP | WNS | TNS | WHS | THS |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Core | 1198 | 48 | 395 | 57 | 0 | 0 | -11.495 | -7600.130 | -0.327 | -20.928 |
| System | 1137 | 48 | 323 | 57 | 14 | 0 | -11.170 | -7085.826 | 0.210 | 0.000 |

System 的 IMEM 使用 6 个 RAMB36E1 和 363 个 LUT，DMEM 使用 8 个 RAMB36E1。稀疏程序镜像允许常量优化，其他程序的资源用量可能不同。警告包括未使用端口位（Synth 8-7129）、DMEM 字节写使能拆分（8-6841）、并行综合条件不足（8-7080）及域外时钟源约束 HD.CLK_SRC 缺失（Timing 38-242）。

Core 最差建立路径从 instr_reg[6] 到 dmem_wdata[0]，最差保持路径从 imem_rdata[0] 到 instr_reg[0]。System 最差建立路径从 IMEM 到 retire_rd_data[1]。脚本的 PASS 检查综合、BRAM 推断、组合环和报告生成。时序需独立判读，当前仅有综合后估计，尚未布局布线或上板。
