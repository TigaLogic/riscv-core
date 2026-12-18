set tb /register_file_tb
create_wave_config register_file
log_wave -r $tb
foreach signal {clk reg_write} {
    add_wave $tb/$signal
}
foreach signal {rd rs1 rs2} {
    add_wave -radix unsigned $tb/$signal
}
foreach signal {wb_data rs1_data rs2_data} {
    add_wave -radix hex $tb/$signal
}
save_wave_config register_file_tb.wcfg
run all
quit
