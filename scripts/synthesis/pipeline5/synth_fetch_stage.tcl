set repo_dir [file normalize [file join [file dirname [info script]] .. .. ..]]
read_verilog -sv $repo_dir/rtl/cores/rv32/pipeline5/core/fetch/fetch_stage.sv
synth_design -top fetch_stage -part xc7z020clg400-1 -mode out_of_context
report_utilization -file utilization.rpt
