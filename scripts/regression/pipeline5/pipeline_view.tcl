# Batch XSim: log, save a wave configuration and a VCD of the named signals.
# WAVE_MARKER, if set, is a time in ps to mark in the configuration.
set groups {
    Fetch   {if_req_valid if_req_ready if_req_pc redirect_valid redirect_pc}
    Slots   {id_full id_pc ex_full ex_pc mem_full mem_pc wb_full wb_pc}
    Execute {id_load_wait ex_fire ex_hit_mem ex_hit_wb ex_saved ex_a ex_b ex_result}
    MDU     {mdu_req_valid mdu_req_ready mdu_issued mdu_rsp_valid mdu_rsp_ready mdu_result}
    Data    {d_req_valid d_req_ready d_addr d_wstrb d_wdata d_rsp_valid d_rsp_ready d_rdata ram_en}
    Retire  {commit_ready retire_valid retire_order rd_we rd rd_data cancel_ex stop fault fault_cause}
}
log_wave *
log_wave -r tb/dut/*
open_vcd waves.vcd
foreach {name signals} $groups {foreach signal $signals {log_vcd $signal}}
log_vcd clk
log_vcd rst_n
create_wave_config waves
add_wave -radix bin clk rst_n
foreach {name signals} $groups {
    set group [add_wave_group $name]
    foreach signal $signals {add_wave -into $group -radix hex $signal}
}
if {[info exists env(WAVE_MARKER)]} {add_wave_marker -name first_mismatch $env(WAVE_MARKER) ps}
save_wave_config waves.wcfg
run all
flush_vcd
close_vcd
quit
