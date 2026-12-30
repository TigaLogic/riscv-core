set tb /load_store_unit_tb
create_wave_config load_store_unit
log_wave -r $tb
foreach signal {alu_result rs2_data dmem_rdata dmem_addr dmem_wdata load_result} {
    add_wave -radix hex $tb/$signal
}
foreach signal {funct3 mem_read mem_write dmem_wstrb misalign} {
    add_wave -radix bin $tb/$signal
}
foreach signal {instr int_rs1_data int_rs2_data int_imm int_alu_result int_addr int_wdata int_rdata int_load_result} {
    add_wave -radix hex $tb/$signal
}
foreach signal {clk int_funct3 int_mem_read int_mem_write int_wstrb int_misalign access_fault illegal_instr request_allowed fault_now execute_en dmem_ren dmem_wen} {
    add_wave -radix bin $tb/$signal
}
save_wave_config load_store_unit_tb.wcfg
run all
quit
