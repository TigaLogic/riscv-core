# Standalone synthesis of data_memory.
set repo_dir [file normalize [file join [file dirname [info script]] ../../..]]
read_verilog -sv [list \
    [file join $repo_dir rtl/cores/rv32/single_cycle/memory/data_memory.sv]]
synth_design -top data_memory -part xc7z020clg400-1 -mode out_of_context

report_utilization -file utilization.rpt
report_timing_summary -report_unconstrained -file timing_summary.rpt
report_property [current_design] -file design_properties.rpt
write_checkpoint -force data_memory_synth.dcp
