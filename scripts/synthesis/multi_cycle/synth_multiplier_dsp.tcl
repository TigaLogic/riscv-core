# Run in an isolated build directory. Compile the production list only.
set repo_dir [file normalize [file join [file dirname [info script]] ../../..]]
set list_file [open [file join $repo_dir configs/multi_cycle/rtl.f] r]
set sources {}
while {[gets $list_file line] >= 0} {
    set path [string trim $line]
    if {$path ne "" && ![string match "#*" $path]} {
        lappend sources [file normalize [file join $repo_dir $path]]
    }
}
close $list_file

create_project -in_memory -part xc7z020clg400-1
read_verilog -sv $sources
synth_design -top multiplier_dsp -mode out_of_context
create_clock -name cpu_clk -period 10.0 [get_ports clk]
# Model boundary registers with zero external data delay.
set_input_delay 0 -clock cpu_clk [get_ports -filter {DIRECTION == IN && NAME != clk}]
set_output_delay 0 -clock cpu_clk [all_outputs]
report_utilization -hierarchical -file hierarchy.rpt
report_utilization -file utilization.rpt
report_timing_summary -report_unconstrained -file timing_summary.rpt
report_drc -checks [get_drc_checks LUTLP-1] -file loops.rpt
if {[llength [get_drc_violations -quiet]]} {error "Combinational loop"}
set dsps [get_cells -hierarchical -filter {REF_NAME == DSP48E1}]
puts "DSP48E1 count: [llength $dsps]"
if {![llength $dsps]} {error "No DSP48E1 inferred"}
foreach cell $dsps {
    puts "DSP mapping: $cell"
}
write_checkpoint -force multiplier_dsp.dcp
puts "PASS: synthesized multiplier_dsp"
