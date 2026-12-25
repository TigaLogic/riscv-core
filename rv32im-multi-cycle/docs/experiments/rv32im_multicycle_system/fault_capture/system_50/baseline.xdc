create_clock -name cpu_clk -period 20.000 [get_ports clk]
set_input_delay 0 -clock cpu_clk [get_ports -filter {DIRECTION == IN && NAME != clk}]
set_output_delay 0 -clock cpu_clk [all_outputs]
set_property HD.CLK_SRC BUFGCTRL_X0Y0 [get_ports clk]
