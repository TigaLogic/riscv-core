set tb /instruction_memory_tb
create_wave_config imem
foreach name {dut dut_small dut_top dut_sparse} {
    set dut $tb/$name
    log_wave -r $dut
    foreach signal {imem_addr byte_offset word_offset word_index imem_rdata} {
        add_wave -radix hex $dut/$signal
    }
    add_wave $dut/address_valid
    add_wave $dut/imem_access_fault
}
save_wave_config imem_tb.wcfg
run all
quit
