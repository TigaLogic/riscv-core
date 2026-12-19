set tb /rv32im_instruction_decoder_tb
create_wave_config rv32im_instruction_decoder
log_wave -r $tb
add_wave -radix hex $tb/instr
foreach signal {opcode funct3 funct7 rs1 rs2 rd} {
    add_wave -radix hex $tb/$signal
}
foreach signal {alu_op imm_sel alu_src_a alu_src_b exec_sel mdu_op wb_sel next_pc_sel} {
    add_wave -radix bin $tb/$signal
}
foreach signal {branch_en reg_write mem_read mem_write illegal_instr ecall_req ebreak_req} {
    add_wave $tb/$signal
}
save_wave_config rv32im_instruction_decoder_tb.wcfg
run all
quit
