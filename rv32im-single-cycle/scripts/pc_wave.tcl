set tb /program_counter_tb
create_wave_config program_counter
log_wave -r $tb
foreach signal {clk rst pc_en} {
    add_wave $tb/$signal
}
foreach signal {next_pc pc_default pc_relocated} {
    add_wave -radix hex $tb/$signal
}
save_wave_config program_counter_tb.wcfg
run all
quit
