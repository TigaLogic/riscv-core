# pynq_z2_multicycle_top 规范

[RTL](../../../../fpga/pynq_z2/rtl/multi_cycle/pynq_z2_multicycle_top.sv) · [约束](../../../../fpga/pynq_z2/constraints/multi_cycle/pynq_z2.xdc) · [验证与实现记录](../experiments/pynq_z2_multicycle_top/verification.md)

板级顶层只使用 PL，在 [rv32im_multicycle_system](../../../../rtl/cores/rv32/multi_cycle/top/rv32im_multicycle_system.sv) 外提供时钟、复位和状态显示。ENABLE_M=1，System 与 Core 的 RTL 未修改。

## 接口

全部引脚为 LVCMOS33，分配沿用单周期版本已上板的引脚。

| 端口 | 引脚 | 含义 |
|---|---|---|
| sysclk | H16 | 125 MHz 输入，来自以太网 PHY |
| btn_reset | D19 | BTN0，高有效复位 |
| led[0] | R14 | 运行中 |
| led[1] | P14 | PASS |
| led[2] | N16 | FAIL |
| led[3] | M14 | 时钟就绪且复位已释放 |

| led[3:0] | 状态 |
|---|---|
| 0000 | 复位，或时钟未锁定 |
| 1001 | 运行中。自检约 37 µs，肉眼看不到 |
| 1010 | PASS |
| 1100 | FAIL |

参数 IMEM_INIT_FILE 指定 ROM 镜像，WATCHDOG_WIDTH 默认 16。

## 时钟与复位

- Clocking Wizard 由 125 MHz 产生 50 MHz CPU 时钟。IP 提供 8 ns 主时钟约束。
- 按钮和失锁各自异步置位一条三级 ASYNC_REG 链，再同步释放。两者合并后由单个寄存器 cpu_rst_n 驱动 CPU，CPU 只看到同步复位。
- 按钮不复位 MMCM，按住时 CPU 时钟继续运行，避免按键使 BRAM 时钟出现毛刺。这与单周期顶层不同。
- 复位保留 DMEM 内容，自检程序在读取前先写入所用地址。

## 判定

- PASS 需同时满足：最近一次写入 x31 的提交值为 0x600DCAFE，CPU 因 EBREAK 停止，看门狗未超时。
- 其他停止原因、签名不符或超时均为 FAIL。看门狗计 65,536 个运行拍，约 1.3 ms，只影响 LED，不改变 CPU 状态。
- 提交信号先寄存一拍再比较签名。EBREAK 至少晚三拍停止，紧跟在签名写入后的 EBREAK 也能正确判定。

BTN0 和 LED 没有外部同步时钟，约束中设为假路径。CPU 时钟域内的路径（包括复位）全部参与时序检查。
