set tb /rv32im_system_top_tb
create_wave_config rv32im_system_top
log_wave -r $tb
foreach signal {clk rst halted fault stop_reason commit_valid commit_reg_write pc_en rf_we dmem_ren dmem_wen exec_sel} {
    add_wave -radix bin $tb/$signal
}
foreach signal {debug_pc commit_pc commit_instr commit_next_pc commit_rd commit_wdata imem_rdata dmem_addr dmem_wdata dmem_wstrb reason_now mdu_op mdu_result alu_result exec_result} {
    add_wave -radix hex $tb/$signal
}
save_wave_config rv32im_system_top_tb.wcfg
run all
quit
