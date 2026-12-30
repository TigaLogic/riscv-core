# PYNQ-Z2 FPGA Top

## Board interface and clock

Target device is xc7z020clg400-1. The wrapper [pynq_z2_top](../../../../fpga/pynq_z2/rtl/single_cycle/pynq_z2_top.sv) instantiates the existing RV32IM system and Clocking Wizard. The script uses a 125 MHz single-ended input clock and an MMCM with generated CPU output clock. The Wizard IP generates the 8 ns primary clock constraint, which is propagated to sysclk. The initial requested CPU frequency is 10 MHz; the implementation script accepts a requested frequency in MHz and verifies the actual routed timing before writing a bitstream.

[Pin constraints](../../../../fpga/pynq_z2/constraints/single_cycle/pynq_z2.xdc) use LVCMOS33 for each signal.

| Port | Pin | Board function |
|---|---|---|
| sysclk | H16 | 125 MHz PHY reference clock to PL |
| btn_reset | D19 | BTN0, active high |
| led[0] | R14 | CPU running |
| led[1] | P14 | PASS |
| led[2] | N16 | FAIL |
| led[3] | M14 | clock ready, reset released |

The [TUL user manual, section 5](https://dpoauwgwqsy2x.cloudfront.net/Download/PYNQ_Z2_User_Manual_v1.1.pdf#page=9) identifies H16 as the 125 MHz reference from the Ethernet PHY, available to the PL independently of the PS while the PHY is out of reset.

The original master XDC download link is provided by the [PYNQ project support page](https://discuss.pynq.io/t/pynq-z2-xdc-master-constraint-file-missing/2335/2). Its original TUL archive URL did not resolve in this environment. The downloaded [PYNQ-Z2 v1.0 XDC archive backup](https://github.com/k16blfurm/Pynq-Z2-XDC-and-Board-File/blob/master/pynq-z2_v1.0.xdc.zip) contains the original 2020-08-20 XDC and Tcl files. All six package pin assignments, their LVCMOS33 standard and the 8 ns oscillator constraint were checked against that XDC and the [AMD Xilinx PYNQ constraints](https://github.com/Xilinx/BNN-PYNQ/blob/master/bnn/src/library/script/pynqZ1-Z2/pynqZ1-Z2.xdc). The SHA-256 of the downloaded archive is `60e6d72e3fd9d8771da60567e038be2e69baf9a95290b627a4955aa89c3048f3`. Only the six used pin assignments are included in the project XDC.

## Reset and status

BTN0 asynchronously resets the Wizard. BTN0 and loss of LOCKED each assert a separate initialized three-stage ASYNC_REG chain (button_reset_pipe and lock_reset_pipe). Each chain shifts out its asserted value across three rising CPU edges after its own source clears. The two synchronized outputs combine into the Core synchronous reset. During reset all LEDs are off. The output status is meaningful after clock lock and reset release.

| led[3:0] | Meaning |
|---|---|
| 0000 | Reset or clock not ready |
| 1001 | CPU running |
| 1010 | PASS |
| 1100 | FAIL |

The Core, memory and trace interface are reused. The self-test image defaults to pynq_z2_self_test.hex, at PC zero; IMEM and DMEM each have 256 words. DMEM begins at 0x1000.

The program checks every normal RV32I/M computational mnemonic and stops with EBREAK. PASS requires a successful x31 commit carrying 0x600DCAFE, followed by EBREAK with no fault and no timeout. FAIL is issued for ECALL, illegal instructions, any CPU fault, EBREAK with another signature or a watchdog timeout. The program's error branch writes 0xBAD00BAD to DMEM 0x1028 and loads x31 before EBREAK. The 12-bit watchdog counts 4096 active cycles; timeout drives only the board status. Reset clears the monitor state. The board program initializes all operands and accessed data before use, so each reset can repeat the test.

The input button and LEDs have no external synchronous receiver/launch clock. Their asynchronous paths are designated false paths by the XDC. The generated CPU clock and synchronous Core reset are timed.

## Run

From the repository root:

```bash
bash fpga/pynq_z2/scripts/single_cycle/build_pynq_z2_self_test.sh
bash fpga/pynq_z2/scripts/single_cycle/run_pynq_z2_tb.sh iverilog
source /path/to/Vivado/2024.1/settings64.sh
bash scripts/regression/single_cycle/run_pynq_z2_regression.sh
bash fpga/pynq_z2/scripts/single_cycle/run_pynq_z2_impl.sh 10
```

The board testbench checks the full independent reference trace twice, final written registers and DMEM signature, clock period, reset synchronization, explicit failure, EBREAK without signature, ECALL, illegal instruction and watchdog timeout. Icarus uses a functional 10 MHz model of the Wizard; XSim uses the generated IP and actual unisims model. See the [implementation report](../experiments/pynq_z2/verification.md) for the routed frequency, paths, and reproduction commands, and the [board programming guide](../experiments/pynq_z2/board_programming.md) for JTAG programming.
