# One independent RV32IM out-of-context run per top and frequency.
lassign $argv top mhz
if {$top ni {rv32im_multicycle_core rv32im_multicycle_system} || $mhz ni {50 100}} {
    error "Expected RV32IM Core or System and 50 or 100 MHz"
}
set repo_dir [file normalize [file join [file dirname [info script]] ../../..]]
set_param general.maxThreads 4
create_project -in_memory -part xc7z020clg400-1
set list_file [open [file join $repo_dir configs/multi_cycle/rtl.f] r]
set sources {}
while {[gets $list_file line] >= 0} {
    set path [string trim $line]
    if {$path ne "" && ![string match "#*" $path]} {
        lappend sources [file normalize [file join $repo_dir $path]]
    }
}
close $list_file
read_verilog -sv $sources
set generics [list ENABLE_M=1]
if {$top eq "rv32im_multicycle_system"} {
    set rom [file normalize smoke_imem.hex]
    set ram [file normalize smoke_dmem.hex]
    read_mem [list $rom $ram]
    lappend generics IMEM_INIT_FILE=$rom DMEM_INIT_FILE=$ram
}

# Preserve Step 11 boundary delays. A fixed OOC clock origin models a global
# clock entering this block; no multicycle paths or false paths are added.
set xdc [open baseline.xdc w]
puts $xdc [format {create_clock -name cpu_clk -period %.3f [get_ports clk]} [expr {1000.0/$mhz}]]
puts $xdc {set_input_delay 0 -clock cpu_clk [get_ports -filter {DIRECTION == IN && NAME != clk}]}
puts $xdc {set_output_delay 0 -clock cpu_clk [all_outputs]}
puts $xdc {set_property HD.CLK_SRC BUFGCTRL_X0Y0 [get_ports clk]}
close $xdc
read_xdc baseline.xdc
synth_design -top $top -mode out_of_context -generic $generics
report_utilization -file synth_utilization.rpt
opt_design
place_design
phys_opt_design
route_design
write_checkpoint -force routed.dcp

report_route_status -file route.rpt
report_clocks -file clocks.rpt
check_timing -verbose -file checks.rpt
report_timing_summary -delay_type min_max -report_unconstrained -max_paths 10 -file timing.rpt
report_timing -delay_type max -max_paths 10 -input_pins -file setup.rpt
report_timing -delay_type min -max_paths 10 -input_pins -file hold.rpt
report_timing -delay_type max -from [all_registers] -to [all_registers] -max_paths 10 -input_pins -file internal.rpt
report_utilization -file utilization.rpt
report_utilization -hierarchical -file hierarchy.rpt
report_high_fanout_nets -max_nets 15 -file fanout.rpt
report_drc -file drc.rpt
if {[llength [get_drc_violations -quiet -filter {SEVERITY == Error}]]} {
    error "Post-route DRC error"
}
puts "ROUTED: $top $mhz MHz"
