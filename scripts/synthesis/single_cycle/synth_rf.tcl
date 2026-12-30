# Standalone synthesis of the fixed RV32 integer register file.
set repo_dir [file normalize [file join [file dirname [info script]] ../../..]]
read_verilog -sv [file join $repo_dir rtl/common/register_file/register_file.sv]
synth_design -top register_file -part xc7z020clg400-1 -mode out_of_context

# v0.1 has no specified standalone timing constraints.
report_utilization -file utilization.rpt
report_timing_summary -report_unconstrained -file timing_summary.rpt
report_property [current_design] -file design_properties.rpt
write_checkpoint -force register_file_synth.dcp
