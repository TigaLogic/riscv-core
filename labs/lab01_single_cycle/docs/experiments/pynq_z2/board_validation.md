# Lab 01 — RV32IM Single-Cycle CPU — PYNQ-Z2 Board Validation

- Date: 2026-12-20
- Host: Ubuntu 22.04.5 LTS
- Vivado / hw_server: 2024.1.1
- [FPGA implementation and simulation record](verification.md)
- [Board programming and reset procedure](board_programming.md)

## Qualified design

The existing routed 6.25 MHz build, build/legacy/single_cycle/pynq_z2/implementation/run.6.25MHz.vBgLl3yP/, was selected for hardware validation. The bitstream header reports pynq_z2_top, Vivado 2024.1.1, device 7z020clg400 and generation on 2026-12-18 at 22:51:56. The 4,045,673-byte file matches the original SHA-256 manifest:

```text
420e54233b4a08c82b5656e8c336b8fb44362af21b4057f2a8a4c8b67537a76b
```

The baseline Git revision is d0ae1ff, with the PYNQ-Z2 implementation files still in the working tree. The original routed checkpoint and synthesis logs identify the CPU self-test ROM and board top. The archived implementation reports confirm WNS +14.480 ns, WHS +0.122 ns, 0 unconstrained internal endpoints, 3433/3433 routed nets and zero DRC errors or critical warnings. The 17 documented ordinary DRC warnings concern the combinational DSPs and PL-only design.

## USB-JTAG and FPGA programming

The PYNQ-Z2 was configured in JTAG boot mode. Set JP1 to JTAG with the board powered off and then power it on, because the boot-mode strapping pins are sampled at power-on reset. XSCT read BOOT_MODE at 0xF800025C as 0, confirming JTAG mode. See the [AMD boot-mode documentation](https://docs.amd.com/r/en-US/ug585-zynq-7000-SoC-TRM/Boot-Mode-Pin-Settings).

Actual USB enumeration identified FT2232C/D/H (VID:PID 0403:6010), vendor Xilinx and model TUL, at bus 003 device 006. Vivado FTDI, Digilent and PCUSB cable-driver udev rules were installed, and the USB-JTAG device was accessible.

Vivado Tcl Hardware Manager connected to the local hw_server and detected one JTAG target, with arm_dap_0 and xc7z020_1 in its scan chain. The FPGA PART is xc7z020 and its JTAG IDCODE is 0x23727093.

At 10:30 local time on 2026-12-20, the timing-qualified 6.25 MHz CPU bitstream was programmed successfully. Vivado verified the FPGA configuration against the bitstream and its mask, generated from the routed checkpoint. DONE remained asserted after readback verification.

| Configuration field | Result |
|---|---:|
| REGISTER.IR.BIT5_DONE | 1 |
| CONFIG_STATUS DONE pin | 1 |
| End of startup (EOS) | 1 |
| CRC error | 0 |
| INIT_B pin | 1 |
| Configuration readback | PASS |

The Hardware Manager exited with status 0. It detected zero supported debug cores. The design was programmed through volatile PL JTAG configuration.

- [USB/cable environment and bitstream hash](logs/hardware_2026-12-20/hardware_environment.txt)
- [BOOT_MODE register read](logs/hardware_2026-12-20/boot_mode.txt)
- [Actual Vivado programming and readback log](logs/hardware_2026-12-20/vivado_programming.txt)
- [Final configuration register values](logs/hardware_2026-12-20/device_configuration.txt)

## User-confirmed hardware validation

At approximately 10:31 local time, the user directly confirmed the following visual observations on the physical PYNQ-Z2:

> LD1、LD3 点亮，按住 BTN0 全灭，松开后恢复

| Hardware test | Expected | Actual user-confirmed result |
|---|---|---|
| CPU self-test after programming | LED3:LED0 = 1010 | LD1 and LD3 illuminated, other user LEDs off |
| BTN0 held | 0000 | All four user LEDs off |
| BTN0 released | 1010 | LD1 and LD3 illuminated again |

**Final hardware validation: PASS, confirmed by the user.** The board's LED PASS indicates the implemented signature monitor observed an architectural x31 write of 0x600DCAFE and a fault-free EBREAK before the watchdog expired. The user-confirmed restart verifies that BTN0 clears the visible state and the program successfully repeats. The detailed architectural trace was validated in the preceding simulation regression.

The board was left programmed with the verified original CPU image. The programming operation used JTAG and the board's volatile PL configuration memory.

## Reproduction

Use the [JTAG board programming guide](board_programming.md) for physical setup, and from a local shell with Vivado 2024.1.1 in PATH, run the programming script with the timing-qualified bitstream path:

```bash
source /path/to/Vivado/2024.1/settings64.sh
arch_dir="$(pwd)" # Run from the repository root
mkdir -p "$arch_dir/build/pynq_z2/hardware"
run_dir="$(mktemp -d "$arch_dir/build/pynq_z2/hardware/run.XXXXXXXX")"
cd "$run_dir"
vivado -mode batch -source "$arch_dir/fpga/pynq_z2/scripts/single_cycle/program_pynq_z2.tcl" \
    -log vivado.log -journal vivado.jou \
    -tclargs "$arch_dir/build/legacy/single_cycle/pynq_z2/implementation/run.6.25MHz.vBgLl3yP/pynq_z2_top.bit"
```

The script checks for exactly one connected JTAG target and one XC7Z020 FPGA, assigns the file, programs only that device, checks DONE, and reports the detected ILA count. For a new implementation, substitute its qualified bitstream path. Observe the LEDs and test BTN0 as described above.

The official RISC-V architectural test suite remains outside the completed Lab 01 regression. The project-specific functional regression covers all 48 base and M-extension instruction mnemonics.
