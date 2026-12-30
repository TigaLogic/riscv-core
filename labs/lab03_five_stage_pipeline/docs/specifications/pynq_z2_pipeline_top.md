# pynq_z2_pipeline_top 规范

[RTL](../../../../fpga/pynq_z2/rtl/pipeline5/pynq_z2_pipeline_top.sv) · [约束](../../../../fpga/pynq_z2/constraints/multi_cycle/pynq_z2.xdc) · [验证与实现记录](../experiments/pynq_z2_pipeline_top/verification.md)

板级顶层只使用 PL，在 [rv32im_pipeline_system](../../../../rtl/cores/rv32/pipeline5/top/rv32im_pipeline_system.sv) 外提供时钟、复位和状态显示。ENABLE_M=1，DIV_STEPS=2。系统与核的 RTL 未修改。

端口、引脚、LED 含义、复位方式和 PASS 判定与[多周期板级顶层](../../../lab02_multi_cycle/docs/specifications/pynq_z2_multicycle_top.md)相同，约束文件直接引用同一份。下面只列差异。

- 时钟 IP 名为 pynq_z2_pipeline_clk_wiz，由 125 MHz 产生 50 MHz。
- cpu_rst_n 由片内寄存器驱动，核和存储适配器只看到同步复位。
- 退休信号寄存一拍后再比较签名。流水线可在相邻两拍退休签名写入和 EBREAK，此时 signature_match 与 fault 在同一拍变为有效，仍判为 PASS。
- 自检约 14 µs，肉眼看不到 1001。
