# Implement the PYNQ-Z2 board top with a generated Clocking Wizard.
# The bitstream is written only after routed timing and DRC pass.
set repo_dir [file normalize [file join [file dirname [info script]] .. .. .. ..]]
lassign $argv freq_mhz image
set top pynq_z2_pipeline_top
create_project pynq_z2 ./project -part xc7z020clg400-1
set_property target_language Verilog [current_project]
set_property source_mgmt_mode None [current_project]
set list_file [open [file join $repo_dir configs pipeline5 rtl.f] r]
set sources {}
while {[gets $list_file line] >= 0} {
    set path [string trim $line]
    if {$path ne "" && ![string match "#*" $path]} {
        lappend sources [file normalize [file join $repo_dir $path]]
    }
}
close $list_file
add_files -norecurse [concat $sources [list [file join $repo_dir fpga pynq_z2 rtl pipeline5 $top.sv] $image]]
set_property file_type {Memory Initialization Files} [get_files $image]
set_property top $top [current_fileset]
add_files -fileset constrs_1 -norecurse [file normalize [file join $repo_dir fpga pynq_z2 constraints multi_cycle pynq_z2.xdc]]

create_ip -name clk_wiz -vendor xilinx.com -library ip -module_name pynq_z2_pipeline_clk_wiz
set_property -dict [list \
    CONFIG.PRIM_IN_FREQ {125.000} \
    CONFIG.CLKOUT1_REQUESTED_OUT_FREQ $freq_mhz \
    CONFIG.USE_RESET {false} \
    CONFIG.USE_LOCKED {true}] [get_ips pynq_z2_pipeline_clk_wiz]
generate_target all [get_ips pynq_z2_pipeline_clk_wiz]
report_property [get_ips pynq_z2_pipeline_clk_wiz] -file clock_wizard.rpt
update_compile_order -fileset sources_1

launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {error "Synthesis did not complete"}
open_run synth_1
report_utilization -file synth_utilization.rpt
close_design
launch_runs impl_1 -to_step route_design -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {error "Implementation did not complete"}
open_run impl_1

report_utilization -file utilization.rpt
report_utilization -hierarchical -file hierarchy.rpt
report_timing_summary -report_unconstrained -max_paths 10 -file timing.rpt
report_timing -delay_type max -max_paths 20 -unique_pins -input_pins -file setup.rpt
report_timing -delay_type min -max_paths 20 -unique_pins -input_pins -file hold.rpt
check_timing -verbose -file checks.rpt
report_drc -file drc.rpt
report_methodology -file methodology.rpt
report_route_status -file route.rpt
report_clocks -file clocks.rpt
report_clock_interaction -delay_type min_max -file clock_interaction.rpt
report_io -file io.rpt
report_exceptions -file exceptions.rpt
report_cdc -details -file cdc.rpt
source [file join $repo_dir fpga pynq_z2 scripts pipeline5 report_path_groups.tcl]
report_path_groups max setup_groups.rpt
report_path_groups min hold_groups.rpt
write_checkpoint -force routed.dcp
write_verilog -force -mode funcsim routed_funcsim.v

set setup [get_property SLACK [get_timing_paths -delay_type max -max_paths 1]]
set hold [get_property SLACK [get_timing_paths -delay_type min -max_paths 1]]
set violations [get_drc_violations -quiet -filter {SEVERITY == Error || SEVERITY == {Critical Warning}}]
set fd [open timing.rpt r]; set timing [read $fd]; close $fd
set fd [open checks.rpt r]; set checks [read $fd]; close $fd
set result [open implementation_result.txt w]
puts $result "Requested CPU frequency (MHz): $freq_mhz"
puts $result "Worst setup slack (ns): $setup"
puts $result "Worst hold slack (ns): $hold"
puts $result "DRC errors or critical warnings: [llength $violations]"
# This line also covers pulse width.
set met [string match "*All user specified timing constraints are met.*" $timing]
puts $result "All timing constraints met: $met"
close $result
if {!$met || $setup < 0 || $hold < 0 || [llength $violations]} {
    puts "IMPLEMENTATION TIMING OR DRC FAILED"
    exit 3
}
foreach check {no_clock unconstrained_internal_endpoints loops latch_loops} {
    if {![regexp "checking $check \\(0\\)" $checks]} {error "check_timing: $check"}
}
write_bitstream -force $top.bit
puts "BITSTREAM: $top $freq_mhz MHz"
