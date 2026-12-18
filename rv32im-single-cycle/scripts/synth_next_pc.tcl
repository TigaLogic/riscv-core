# Standalone synthesis of next_pc_logic.
set arch_dir [file normalize [file join [file dirname [info script]] ..]]
read_verilog -sv [list \
    [file join $arch_dir rtl core decode_ctrl_pkg.sv] \
    [file join $arch_dir rtl core next_pc_logic.sv]]
synth_design -top next_pc_logic -part xc7z020clg400-1 -mode out_of_context

report_utilization -file utilization.rpt
report_timing_summary -report_unconstrained -file timing_summary.rpt
report_property [current_design] -file design_properties.rpt
write_checkpoint -force next_pc_logic_synth.dcp
