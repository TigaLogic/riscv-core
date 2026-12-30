# Standalone synthesis of the default 32-bit combinational ALU.
set repo_dir [file normalize [file join [file dirname [info script]] ../../..]]
read_verilog -sv [list \
    [file join $repo_dir rtl/common/packages/alu_op_pkg.sv] \
    [file join $repo_dir rtl/common/alu/alu.sv]]
synth_design -top alu -part xc7z020clg400-1 -mode out_of_context

report_utilization -file utilization.rpt
report_timing_summary -report_unconstrained -file timing_summary.rpt
report_timing -from [get_ports {a* b* alu_op*}] \
    -to [get_ports alu_result*] -delay_type max -max_paths 5 -file combinational_timing.rpt
report_property [current_design] -file design_properties.rpt
write_checkpoint -force alu_synth.dcp
