# Standalone synthesis of data_memory.
set arch_dir [file normalize [file join [file dirname [info script]] ..]]
read_verilog -sv [list \
    [file join $arch_dir rtl memory data_memory.sv]]
synth_design -top data_memory -part xc7z020clg400-1 -mode out_of_context

report_utilization -file utilization.rpt
report_timing_summary -report_unconstrained -file timing_summary.rpt
report_property [current_design] -file design_properties.rpt
write_checkpoint -force data_memory_synth.dcp
