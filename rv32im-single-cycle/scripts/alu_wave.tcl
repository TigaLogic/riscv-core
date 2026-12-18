set tb /alu_tb
create_wave_config alu
log_wave -r $tb
foreach signal {operand_a operand_b} {
    add_wave -radix hex $tb/$signal
}
add_wave -radix bin $tb/alu_op
foreach signal {result_32 result_64 result_5 result_1} {
    add_wave -radix hex $tb/$signal
}
save_wave_config alu_tb.wcfg
run all
quit
