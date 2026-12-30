# Standalone synthesis of load_store_unit.
set repo_dir [file normalize [file join [file dirname [info script]] ../../..]]
read_verilog -sv [list \
    [file join $repo_dir rtl/common/lsu/load_store_unit.sv]]
synth_design -top load_store_unit -part xc7z020clg400-1 -mode out_of_context

report_utilization -file utilization.rpt
report_timing_summary -report_unconstrained -file timing_summary.rpt
report_property [current_design] -file design_properties.rpt
write_checkpoint -force load_store_unit_synth.dcp
