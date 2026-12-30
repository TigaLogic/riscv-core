set tb /instruction_fetch_tb
create_wave_config instruction_fetch
log_wave -r $tb
add_wave $tb/clk
foreach name {dut dut_relocated dut_top dut_misaligned} {
    set dut $tb/$name
    foreach signal {rst fetch_en} {
        add_wave $dut/$signal
    }
    foreach signal {pc instr} {
        add_wave -radix hex $dut/$signal
    }
    foreach signal {fetch_valid imem_access_fault halted} {
        add_wave $dut/$signal
    }
}
set dut $tb/dut_external
foreach signal {rst fetch_en} {
    add_wave $dut/$signal
}
foreach signal {imem_addr instr} {
    add_wave -radix hex $dut/$signal
}
foreach signal {fetch_valid imem_access_fault halted} {
    add_wave $dut/$signal
}
save_wave_config instruction_fetch_tb.wcfg
run all
quit
