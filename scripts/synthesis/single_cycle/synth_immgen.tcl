# Standalone synthesis of the combinational RV32 immediate generator.
set repo_dir [file normalize [file join [file dirname [info script]] ../../..]]
read_verilog -sv [list \
    [file join $repo_dir rtl/common/packages/imm_sel_pkg.sv] \
    [file join $repo_dir rtl/common/immediate/immediate_generator.sv]]
synth_design -top immediate_generator -part xc7z020clg400-1 -mode out_of_context

report_utilization -file utilization.rpt
report_timing_summary -report_unconstrained -file timing_summary.rpt
report_property [current_design] -file design_properties.rpt
write_checkpoint -force immediate_generator_synth.dcp
