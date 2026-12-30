set tb /branch_unit_tb
create_wave_config branch_unit
log_wave -r $tb
foreach signal {rs1_data rs2_data} {
    add_wave -radix hex $tb/$signal
}
foreach signal {funct3 branch_en branch_taken} {
    add_wave -radix bin $tb/$signal
}
save_wave_config branch_unit_tb.wcfg
run all
quit
