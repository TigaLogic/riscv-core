# Reproducible project-mode implementation using Clocking Wizard IP.
set arch_dir [file normalize [file join [file dirname [info script]] ..]]
set freq_mhz [lindex $argv 0]
if {![string is double -strict $freq_mhz] || $freq_mhz <= 0} {
    error "CPU frequency in MHz must be positive"
}
set image [file join $arch_dir verification programs pynq_z2_self_test.hex]
create_project pynq_z2 ./project -part xc7z020clg400-1
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]
set_property source_mgmt_mode None [current_project]
add_files -norecurse [list \
    [file join $arch_dir .. common rtl alu_op_pkg.sv] \
    [file join $arch_dir rtl core mdu_op_pkg.sv] \
    [file join $arch_dir .. common rtl imm_sel_pkg.sv] \
    [file join $arch_dir rtl core decode_ctrl_pkg.sv] \
    [file join $arch_dir rtl core core_status_pkg.sv] \
    [file join $arch_dir rtl core program_counter.sv] \
    [file join $arch_dir rtl core instruction_decoder.sv] \
    [file join $arch_dir rtl core rv32im_instruction_decoder.sv] \
    [file join $arch_dir .. common rtl register_file.sv] \
    [file join $arch_dir .. common rtl immediate_generator.sv] \
    [file join $arch_dir .. common rtl alu.sv] \
    [file join $arch_dir rtl core mdu.sv] \
    [file join $arch_dir rtl core branch_unit.sv] \
    [file join $arch_dir rtl core next_pc_logic.sv] \
    [file join $arch_dir rtl core load_store_unit.sv] \
    [file join $arch_dir rtl core rv32im_core.sv] \
    [file join $arch_dir rtl memory instruction_memory.sv] \
    [file join $arch_dir rtl memory data_memory.sv] \
    [file join $arch_dir rtl top rv32im_system_top.sv] \
    [file join $arch_dir rtl top pynq_z2_top.sv] \
    $image]
set_property file_type {Memory Initialization Files} [get_files $image]
set_property top pynq_z2_top [current_fileset]
add_files -fileset constrs_1 -norecurse [file join $arch_dir constraints pynq_z2.xdc]

create_ip -name clk_wiz -vendor xilinx.com -library ip -module_name pynq_z2_clk_wiz
set_property -dict [list \
    CONFIG.PRIM_IN_FREQ {125.000} \
    CONFIG.CLKOUT1_REQUESTED_OUT_FREQ $freq_mhz \
    CONFIG.USE_RESET {true} \
    CONFIG.RESET_TYPE {ACTIVE_HIGH} \
    CONFIG.USE_LOCKED {true}] [get_ips pynq_z2_clk_wiz]
generate_target all [get_ips pynq_z2_clk_wiz]
report_property [get_ips pynq_z2_clk_wiz] -file clock_wizard.rpt

update_compile_order -fileset sources_1
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {
    error "Synthesis did not complete"
}
open_run synth_1
report_utilization -file synthesis_utilization.rpt
report_timing_summary -report_unconstrained -file synthesis_timing.rpt
close_design

launch_runs impl_1 -to_step route_design -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
    error "Implementation did not complete"
}
open_run impl_1
report_utilization -file utilization.rpt
report_utilization -hierarchical -file hierarchical_utilization.rpt
report_timing_summary -report_unconstrained -max_paths 5 -file timing_summary.rpt
report_timing -delay_type max -max_paths 5 -file setup_paths.rpt
report_timing -delay_type min -max_paths 5 -file hold_paths.rpt
check_timing -verbose -file check_timing.rpt
report_drc -file drc.rpt
report_methodology -file methodology.rpt
report_route_status -file route_status.rpt
report_clocks -file clocks.rpt
report_clock_utilization -file clock_utilization.rpt
report_io -file io.rpt
report_exceptions -file exceptions.rpt
report_cdc -details -file cdc.rpt
write_checkpoint -force routed.dcp
set setup [get_property SLACK [get_timing_paths -delay_type max -max_paths 1]]
set hold [get_property SLACK [get_timing_paths -delay_type min -max_paths 1]]
set violations [get_drc_violations -quiet -filter {SEVERITY == Error || SEVERITY == {Critical Warning}}]
set result [open implementation_result.txt w]
puts $result "Requested CPU frequency (MHz): $freq_mhz"
puts $result "Worst setup slack (ns): $setup"
puts $result "Worst hold slack (ns): $hold"
puts $result "DRC errors or critical warnings: [llength $violations]"
close $result
if {$setup < 0 || $hold < 0 || [llength $violations] != 0} {
    puts "IMPLEMENTATION TIMING OR DRC FAILED; see reports"
    exit 3
}
# The report must show no unconstrained internal endpoints before generating
# the downloadable bitstream. Intentional asynchronous I/O is documented.
set timing_check [open check_timing.rpt r]
set checks [read $timing_check]
close $timing_check
if {![regexp {checking unconstrained_internal_endpoints \(0\)} $checks]} {
    error "Unconstrained internal timing endpoints"
}
write_bitstream -force pynq_z2_top.bit
set result [open implementation_result.txt a]
puts $result "Bitstream generated: pynq_z2_top.bit"
close $result
