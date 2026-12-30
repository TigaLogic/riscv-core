# Synthesize the integration top with the populated default ROM image.
set repo_dir [file normalize [file join [file dirname [info script]] ../../..]]
set image [file join $repo_dir verification/cores/single_cycle/data/imem_test.hex]
read_verilog -sv [list \
    [file join $repo_dir rtl/common/frontend/program_counter.sv] \
    [file join $repo_dir rtl/cores/rv32/single_cycle/core/instruction_fetch.sv] \
    [file join $repo_dir rtl/cores/rv32/single_cycle/memory/instruction_memory.sv] \
    [file join $repo_dir rtl/cores/rv32/single_cycle/top/instruction_fetch_top.sv]]
read_mem $image
synth_design -top instruction_fetch_top -part xc7z020clg400-1 \
    -mode out_of_context -generic [list INIT_FILE=$image]

# v0.1 has no specified standalone timing constraints.
report_utilization -file utilization.rpt
report_utilization -hierarchical -file hierarchical_utilization.rpt
report_timing_summary -report_unconstrained -file timing_summary.rpt
report_property [current_design] -file design_properties.rpt
write_checkpoint -force instruction_fetch_synth.dcp
