set tb /mdu_tb
create_wave_config mdu
log_wave -r $tb
foreach signal {a b mdu_result} {
    add_wave -radix hex $tb/$signal
}
add_wave -radix bin $tb/mdu_op
foreach signal {mul_a mul_b product dividend_mag divisor_mag quotient_mag remainder_mag quotient remainder} {
    add_wave -radix hex $tb/dut/$signal
}
save_wave_config mdu_tb.wcfg
run all
quit
