set tb /data_memory_tb
create_wave_config data_memory
log_wave -r $tb
add_wave $tb/clk
foreach instance {dut dut_relocated dut_top dut_high} {
    foreach signal {dmem_addr dmem_wdata dmem_rdata} {
        add_wave -radix hex $tb/$instance/$signal
    }
    foreach signal {dmem_ren dmem_wen dmem_wstrb dmem_access_fault} {
        add_wave -radix bin $tb/$instance/$signal
    }
}
save_wave_config data_memory_tb.wcfg
run all
quit
