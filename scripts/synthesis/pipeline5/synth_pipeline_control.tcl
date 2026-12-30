set repo_dir [file normalize [file join [file dirname [info script]] .. .. ..]]
foreach path [split [string trim [read [open $repo_dir/configs/pipeline5/pipeline_control.f]]] "\n"] {
    read_verilog -sv $repo_dir/$path
}
synth_design -top pipeline_control -part xc7z020clg400-1 -mode out_of_context
report_utilization -file utilization.rpt
