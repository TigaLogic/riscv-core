# Standalone synthesis of the combinational RV32I decoder.
set repo_dir [file normalize [file join [file dirname [info script]] ../../..]]
read_verilog -sv [list \
    [file join $repo_dir rtl/common/packages/alu_op_pkg.sv] \
    [file join $repo_dir rtl/common/packages/imm_sel_pkg.sv] \
    [file join $repo_dir rtl/common/packages/decode_ctrl_pkg.sv] \
    [file join $repo_dir rtl/common/decoder/instruction_decoder.sv]]
synth_design -top instruction_decoder -part xc7z020clg400-1 -mode out_of_context

report_utilization -file utilization.rpt
report_timing_summary -report_unconstrained -file timing_summary.rpt
report_property [current_design] -file design_properties.rpt
write_checkpoint -force instruction_decoder_synth.dcp
