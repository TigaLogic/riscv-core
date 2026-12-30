set repo_dir [file normalize [file join [file dirname [info script]] .. .. ..]]
foreach path [split [string trim [read [open $repo_dir/configs/pipeline5/multiplier_pipelined.f]]] "\n"] {
    read_verilog -sv $repo_dir/$path
}
synth_design -top multiplier_pipelined -part xc7z020clg400-1 -mode out_of_context
set dsps [get_cells -hierarchical -filter {REF_NAME == DSP48E1}]
puts "DSP48E1 count: [llength $dsps]"
if {[llength $dsps] != 4} {error "Expected four partial-product DSPs"}
# 10 ns is stricter than the 20 ns project target and matches the Lab 02 record.
create_clock -name cpu_clk -period 10.0 [get_ports clk]
set_input_delay 0 -clock cpu_clk [get_ports -filter {DIRECTION == IN && NAME != clk}]
set_output_delay 0 -clock cpu_clk [all_outputs]
report_utilization -file utilization.rpt
report_timing_summary -file timing_summary.rpt
report_timing -max_paths 5 -file paths.rpt
report_drc -checks [get_drc_checks LUTLP-1] -file loops.rpt
if {[llength [get_drc_violations -quiet]]} {error "Combinational loop"}
foreach d $dsps {
    puts "$d AREG=[get_property AREG $d] BREG=[get_property BREG $d] MREG=[get_property MREG $d] PREG=[get_property PREG $d]"
}
puts "WNS [get_property SLACK [get_timing_paths -setup -max_paths 1]] ns at 10 ns"
