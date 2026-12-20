# PYNQ-Z2 v1.0 master XDC pin assignments (TUL / AMD PYNQ).
# The Clocking Wizard IP supplies the 8 ns primary clock constraint
# and derives the CPU clock from the 125 MHz PL oscillator.
set_property PACKAGE_PIN H16 [get_ports sysclk]
set_property IOSTANDARD LVCMOS33 [get_ports sysclk]

set_property PACKAGE_PIN D19 [get_ports btn_reset]
set_property IOSTANDARD LVCMOS33 [get_ports btn_reset]

set_property PACKAGE_PIN R14 [get_ports {led[0]}]
set_property PACKAGE_PIN P14 [get_ports {led[1]}]
set_property PACKAGE_PIN N16 [get_ports {led[2]}]
set_property PACKAGE_PIN M14 [get_ports {led[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[*]}]
set_property DRIVE 8 [get_ports {led[*]}]
set_property SLEW SLOW [get_ports {led[*]}]

# BTN0 is an asynchronous reset source; LEDs have no external timing clock.
# CPU register-to-register paths, including the synchronous reset, are timed.
set_false_path -from [get_ports btn_reset]
set_false_path -to [get_ports {led[*]}]
