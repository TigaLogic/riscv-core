# Synthesize the integration top with the populated default ROM image.
set arch_dir [file normalize [file join [file dirname [info script]] ..]]
set image [file join $arch_dir verification data imem_test.hex]
read_verilog -sv [list \
    [file join $arch_dir rtl core program_counter.sv] \
    [file join $arch_dir rtl core instruction_fetch.sv] \
    [file join $arch_dir rtl memory instruction_memory.sv] \
    [file join $arch_dir rtl top instruction_fetch_top.sv]]
read_mem $image
synth_design -top instruction_fetch_top -part xc7z020clg400-1 \
    -mode out_of_context -generic [list INIT_FILE=$image]

# v0.1 has no specified standalone timing constraints.
report_utilization -file utilization.rpt
report_utilization -hierarchical -file hierarchical_utilization.rpt
report_timing_summary -report_unconstrained -file timing_summary.rpt
report_property [current_design] -file design_properties.rpt
write_checkpoint -force instruction_fetch_synth.dcp
