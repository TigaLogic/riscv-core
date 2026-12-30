set repo_dir [file normalize [file join [file dirname [info script]] .. .. ..]]
read_verilog -sv $repo_dir/rtl/cores/rv32/pipeline5/core/pipeline/pipeline_register.sv
synth_design -top pipeline_register -part xc7z020clg400-1 -mode out_of_context
report_utilization -file utilization.rpt
