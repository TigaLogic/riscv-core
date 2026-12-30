# RV32IM Single-Cycle — PYNQ-Z2 FPGA Architecture

The standalone PL design uses the PYNQ-Z2 125 MHz PL reference clock and one Clocking Wizard MMCM to supply a common CPU clock. The existing RV32IM Core and independent instruction/data memories are described in the [implemented datapath](rv32im_core_integration.md).

```mermaid
flowchart TD
    OSC["125 MHz PHY reference clock / H16"] --> WIZ["Clocking Wizard / MMCME2_ADV"]
    BTN["BTN0 / D19"] -->|reset| WIZ
    BTN --> RESET["Two 3-stage reset synchronizers + OR"]
    WIZ -->|locked| RESET
    WIZ -->|cpu_clk| RESET
    WIZ -->|cpu_clk| CPU
    WIZ -->|cpu_clk| MON
    RESET -->|cpu_rst| CPU
    RESET -->|cpu_rst| MON
    subgraph BOARD["pynq_z2_top"]
        subgraph SYS["rv32im_system_top"]
            CPU["rv32im_core"]
            ROM["IMEM / 256 words / 0x0000"]
            RAM["DMEM / 256 words / 0x1000"]
            CPU -->|PC| ROM
            ROM -->|instruction / fault| CPU
            CPU -->|address / data / strobes / enables| RAM
            RAM -->|read data / fault| CPU
        end
        CPU -->|registered Commit Trace / halted / fault / stop_reason| MON["Signature comparison and watchdog"]
    end
    MON --> LED["LED0 running / LED1 PASS / LED2 FAIL"]
    RESET --> LED3["LED3 clock ready"]
```

IMEM is populated with the assembled [bare-metal self-test](../../../../software/tests/single_cycle/pynq_z2_self_test.S). The program verifies computational results, address calculations, branches, function calls and memory accesses, then stores its signature at 0x1028 and loads it into x31 before EBREAK. The external monitor receives the existing registered commit interface and qualifies the most recent successful x31 write. The stop state and signature determine the LEDs. A 4096-cycle timeout reports a hanging program. The timeout and monitor do not alter CPU state.

The same CPU clock drives the PC, register file write port, DMEM write port, status, trace and external monitor. Clocking Wizard LOCKED and BTN0 each drive a separate three-stage asynchronous-assertion synchronizer. Their synchronized outputs combine into the CPU synchronous reset. All CPU register-to-register paths use the generated-clock timing constraint.

[Final decoder control table](../specifications/rv32im_instruction_decoder_control_table.md) · [Board specification](../specifications/pynq_z2_top.md) · [Verification and implementation record](../experiments/pynq_z2/verification.md)
