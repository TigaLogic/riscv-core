# Standalone combinational RV32M synthesis. By default use 20 ns;
# an explicit argument sets the input-to-output max-delay budget.
set repo_dir [file normalize [file join [file dirname [info script]] ../../..]]
read_verilog -sv [list \
    [file join $repo_dir rtl/common/packages/mdu_op_pkg.sv] \
    [file join $repo_dir rtl/cores/rv32/single_cycle/core/mdu.sv]]
set max_delay_ns 20.000
if {$argc == 1} {
    set max_delay_ns [lindex $argv 0]
    if {![string is double -strict $max_delay_ns] || $max_delay_ns <= 0} {
        error "Max delay budget must be a positive number of ns"
    }
}
set constraint_file [open mdu_clock_budget.xdc w]
puts $constraint_file [format {set_max_delay %s -from [get_ports {a* b* mdu_op*}] -to [get_ports mdu_result*]} $max_delay_ns]
close $constraint_file
read_xdc mdu_clock_budget.xdc
synth_design -top mdu -part xc7z020clg400-1 -mode out_of_context

report_utilization -file utilization.rpt
report_timing_summary -report_unconstrained -file timing_summary.rpt
report_timing -from [get_ports {a* b* mdu_op*}] -to [get_ports mdu_result*] \
    -delay_type max -max_paths 5 -file combinational_timing.rpt

# Retain actual DSP and carry-cell names to inspect shared multiplier and
# quotient/remainder stage mapping. The full netlist remains under build/.
set report [open hardware_structure.rpt w]
foreach primitive {DSP48E1 CARRY4} {
    set cells [get_cells -hierarchical -filter "REF_NAME == $primitive"]
    puts $report "$primitive count: [llength $cells]"
    foreach cell [lsort $cells] {
        puts $report $cell
    }
    puts $report ""
}
close $report
write_verilog -force -mode funcsim mdu_synth.v
report_property [current_design] -file design_properties.rpt
write_checkpoint -force mdu_synth.dcp

# Load the same clean synthesized checkpoint for each operation. The
# transient case analysis of one report cannot affect any other mode.
set operations {mul mulh mulhsu mulhu div divu rem remu}
for {set op 0} {$op < 8} {incr op} {
    close_design
    open_checkpoint mdu_synth.dcp
    for {set bit 0} {$bit < 3} {incr bit} {
        set_case_analysis [expr {($op >> $bit) & 1}] [get_ports [format {mdu_op[%d]} $bit]]
    }
    report_timing -from [get_ports {a* b*}] -to [get_ports mdu_result*] \
        -delay_type max -max_paths 1 -file [lindex $operations $op]_timing.rpt
}
