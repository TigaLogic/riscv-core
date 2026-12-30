# PYNQ-Z2 JTAG 上板操作 / Board Programming

目标器件 / Target device: xc7z020clg400-1. Vivado 2024.1.x.

## 下载及测试

1. 关闭板卡电源，将 JP1 启动模式跳线切换到 PCB 丝印标识的 JTAG 位置。切换启动模式后必须重新上电，使器件在上电复位时采样新的模式设置。如由 USB 供电，将 J9 电源选择跳线设置为 USB。使用支持数据传输的 Micro USB 线连接 PROG/UART 接口与电脑，再打开电源。
2. 打开 Vivado，进入 Hardware Manager，选择 Open Target → Auto Connect。
3. 选择 xc7z020 器件，点击 Program Device，选择 [实现记录](verification.md) 中通过时序和 DRC 检查的 `pynq_z2_top.bit`，点击 Program。此工程无外部探针文件。
4. 配置后，按住 BTN0 并松开。LED3 点亮表示时钟锁定且已释放复位。程序将自动运行。
5. 正常完成时，LED1 和 LED3 点亮，LED0、LED2 熄灭。LED2 和 LED3 点亮表示自检失败或超时。LED0 持续点亮表示仍在运行。
6. 再按下并松开 BTN0，核对 LED 状态能重新回到 PASS。若 LED3 一直熄灭，检查板卡电源、配置和 125 MHz PHY 参考时钟（PHY 被复位时 H16 时钟会停止）。记录板卡版本、Bitstream SHA-256、配置是否成功、复位前后 LED 状态及测试时间。

| LED3 | LED2 | LED1 | LED0 | 含义 |
|---|---|---|---|---|
| 0 | 0 | 0 | 0 | 复位中或时钟未准备 |
| 1 | 0 | 0 | 1 | 运行中 |
| 1 | 0 | 1 | 0 | PASS |
| 1 | 1 | 0 | 0 | FAIL |

## Download and test

1. With the board powered off, select the PCB-marked JTAG position on JP1. Power-cycle the board after changing JP1 so the new boot mode is sampled at power-on reset. For USB power, select USB on power jumper J9. Connect the PROG/UART Micro USB port to the computer using a data-capable cable and power on the board.
2. In Vivado Hardware Manager, open the hardware target with Auto Connect.
3. Select the xc7z020 device, choose Program Device, and select the timing/DRC-qualified `pynq_z2_top.bit` listed in the [implementation record](verification.md). Program the device. This design has no external probes file.
4. Press and release BTN0. LED3 indicates clock ready and reset released. The self-test runs automatically.
5. PASS is LED1 and LED3 on, LED0 and LED2 off. FAIL or timeout is LED2 and LED3 on. LED0 on indicates execution is still in progress.
6. Press and release BTN0 again and check that PASS returns. If LED3 stays off, check board power, configuration and the 125 MHz PHY reference clock, which stops while the PHY is held in reset. Record the board revision, bitstream SHA-256, programming result, LED states before/after reset, and test time.

This is volatile JTAG configuration of the PL. It is lost when power is removed. The 2026-12-20 [Lab 01 board validation record](board_validation.md) documents actual JTAG programming, configuration readback verification and user-confirmed LED self-test and BTN0 restart. No QSPI configuration-memory programming was performed.

References: [PYNQ-Z2 TUL user manual](https://dpoauwgwqsy2x.cloudfront.net/Download/PYNQ_Z2_User_Manual_v1.1.pdf), [AMD PYNQ-Z2 setup guide](https://pynq.readthedocs.io/en/v3.1/getting_started/pynq_z2_setup.html), [Vivado 2024.1 Hardware Manager](https://docs.amd.com/r/2024.1-English/ug908-vivado-programming-debugging/Opening-Hardware-Target-Connections), [Programming file selection](https://docs.amd.com/r/2024.1-English/ug908-vivado-programming-debugging/Associating-a-Programming-File-with-the-Hardware-Device).
