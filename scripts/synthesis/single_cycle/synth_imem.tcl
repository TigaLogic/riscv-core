# Run in a build directory; source and image paths are relative to this script.
set repo_dir [file normalize [file join [file dirname [info script]] ../../..]]
set image [file join $repo_dir verification/cores/single_cycle/data/imem_test.hex]
read_verilog -sv [file join $repo_dir rtl/cores/rv32/single_cycle/memory/instruction_memory.sv]
read_mem $image

# Use the populated 256-word fixture to characterize a real ROM rather than
# allowing an empty, all-zero initialization to be optimized to constants.
synth_design -top instruction_memory -part xc7z020clg400-1 \
    -mode out_of_context -generic [list INIT_FILE=$image]

report_utilization -file utilization.rpt
report_timing_summary -file timing_summary.rpt
report_property [current_design] -file design_properties.rpt
write_checkpoint -force imem_synth.dcp
