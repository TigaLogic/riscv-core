set tb /next_pc_logic_tb
create_wave_config next_pc_logic
log_wave -r $tb
foreach signal {pc pc_plus4 imm alu_result next_pc} {
    add_wave -radix hex $tb/$signal
}
foreach signal {next_pc_sel branch_taken target_misaligned} {
    add_wave -radix bin $tb/$signal
}
foreach signal {instr int_pc int_pc_plus4 rs1_data rs2_data int_imm int_alu_result int_next_pc} {
    add_wave -radix hex $tb/$signal
}
foreach signal {int_next_pc_sel int_branch_taken int_target_misaligned illegal_instr} {
    add_wave -radix bin $tb/$signal
}
save_wave_config next_pc_logic_tb.wcfg
run all
quit
