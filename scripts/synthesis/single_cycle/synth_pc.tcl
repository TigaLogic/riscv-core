# Standalone synthesis uses the default RESET_VECTOR.
set repo_dir [file normalize [file join [file dirname [info script]] ../../..]]
read_verilog -sv [file join $repo_dir rtl/common/frontend/program_counter.sv]
synth_design -top program_counter -part xc7z020clg400-1 -mode out_of_context

# The architecture does not specify a standalone PC clock period.
report_utilization -file utilization.rpt
report_timing_summary -report_unconstrained -file timing_summary.rpt
report_property [current_design] -file design_properties.rpt
write_checkpoint -force program_counter_synth.dcp
