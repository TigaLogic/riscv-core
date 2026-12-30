set repo_dir [file normalize [file join [file dirname [info script]] .. .. ..]]
set manifest [open $repo_dir/configs/pipeline5/memory_stage.f]
set sources [split [string trim [read $manifest]] "\n"]
close $manifest
foreach top {memory_stage data_memory_adapter} {
    create_project -in_memory -part xc7z020clg400-1
    foreach path $sources {
        read_verilog -sv $repo_dir/$path
    }
    synth_design -top $top -part xc7z020clg400-1 -mode out_of_context
    report_utilization -file $top.rpt
    close_project
}
