set tb /pynq_z2_top_tb
create_wave_config pynq_z2_top
foreach signal {sysclk btn_reset led} {
    log_wave $tb/$signal
    add_wave $tb/$signal
}
foreach signal {cpu_clk locked button_reset_pipe lock_reset_pipe cpu_rst halted fault stop_reason debug_pc commit_valid commit_pc commit_instr commit_next_pc commit_reg_write commit_rd commit_wdata signature_match timed_out watchdog} {
    log_wave $tb/dut/$signal
    add_wave $tb/dut/$signal
}
save_wave_config pynq_z2_top_tb.wcfg
run all
quit
