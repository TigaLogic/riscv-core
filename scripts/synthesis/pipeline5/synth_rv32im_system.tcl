# Run in an isolated build directory containing imem.hex and dmem.hex.
set repo_dir [file normalize [file join [file dirname [info script]] .. .. ..]]
create_project -in_memory -part xc7z020clg400-1
foreach path [split [string trim [read [open $repo_dir/configs/pipeline5/rtl.f]]] "\n"] {
    read_verilog -sv [file normalize $repo_dir/$path]
}

proc constrain {period} {
    create_clock -name cpu_clk -period $period [get_ports clk]
    set_input_delay 0 -clock cpu_clk [get_ports -filter {DIRECTION == IN && NAME != clk}]
    set_output_delay 0 -clock cpu_clk [all_outputs]
}
proc check_netlist {tag} {
    if {[llength [get_cells -quiet -hierarchical -filter {REF_NAME =~ LD*}]]} {error "Latches in $tag"}
    report_drc -checks [get_drc_checks LUTLP-1] -file ${tag}_loops.rpt
    if {[llength [get_drc_violations -quiet]]} {error "Combinational loop in $tag"}
}
proc cells {filter} {return [llength [get_cells -quiet -hierarchical -filter $filter]]}
proc describe {path} {
    return "[get_property SLACK $path] ns, [get_property DATAPATH_DELAY $path] ns [get_property LOGIC_LEVELS $path] levels [get_property STARTPOINT_PIN $path] -> [get_property ENDPOINT_PIN $path]"
}

foreach top {pipeline_mdu rv32im_pipeline_core rv32im_pipeline_system} {
    # close_design deletes local images, so keep private copies.
    set rom [file normalize ${top}_imem.hex]
    set ram [file normalize ${top}_dmem.hex]
    file copy imem.hex $rom
    file copy dmem.hex $ram
    set options {}
    if {$top ne "pipeline_mdu"} {set options {ENABLE_M=1}}
    if {$top eq "rv32im_pipeline_system"} {
        read_mem [list $rom $ram]
        lappend options IMEM_INIT_FILE=$rom DMEM_INIT_FILE=$ram
    }
    if {[llength $options]} {set options [list -generic $options]}
    synth_design -top $top -mode out_of_context {*}$options
    if {[cells {REF_NAME == DSP48E1}] != 4} {error "Expected 4 DSPs in $top"}
    constrain 10.0
    check_netlist $top
    report_utilization -file ${top}_utilization.rpt
    report_utilization -hierarchical -file ${top}_hierarchy.rpt
    report_timing -max_paths 10 -unique_pins -file ${top}_paths.rpt
    puts "SYNTH $top 10 ns: [describe [get_timing_paths -setup -max_paths 1]]"
    if {$top ne "rv32im_pipeline_system"} {close_design}
}

# Reuse the system netlist at the current 50 MHz target.
reset_timing
constrain 20.0
set_property HD.CLK_SRC BUFGCTRL_X0Y0 [get_ports clk]
opt_design
place_design
phys_opt_design
route_design
check_netlist routed
set regs [all_registers]
report_timing_summary -max_paths 10 -file routed_timing.rpt
report_timing -from $regs -to $regs -max_paths 20 -unique_pins -file routed_paths.rpt
report_utilization -hierarchical -file routed_utilization.rpt
set setup [get_timing_paths -setup -max_paths 1]
set hold [get_timing_paths -hold -max_paths 1 -from $regs -to $regs]
puts "ROUTE setup: [describe $setup]"
puts "ROUTE internal hold: [describe $hold]"
puts "ROUTE port hold: [describe [get_timing_paths -hold -max_paths 1]]"
puts "ROUTE cells: LUT [cells {REF_NAME =~ LUT*}] FF [cells {REF_NAME =~ FD*}]"
if {[get_property SLACK $setup] < 0 || [get_property SLACK $hold] < 0} {error "50 MHz missed"}
puts "PASS: routed at 20 ns"
write_checkpoint -force routed.dcp
