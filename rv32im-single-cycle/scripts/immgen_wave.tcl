set tb /immediate_generator_tb
create_wave_config immediate_generator
log_wave -r $tb
add_wave -radix hex $tb/instr
add_wave -radix bin $tb/imm_sel
foreach signal {imm_i imm_s imm_b imm_u imm_j} {
    add_wave -radix hex $tb/dut/$signal
}
add_wave -radix hex $tb/imm
save_wave_config immediate_generator_tb.wcfg
run all
quit
