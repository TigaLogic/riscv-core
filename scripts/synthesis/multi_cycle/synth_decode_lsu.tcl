# Run in an isolated build directory. Compile the production list only.
set repo_dir [file normalize [file join [file dirname [info script]] ../../..]]
set list_file [open [file join $repo_dir configs/multi_cycle/rtl.f] r]
set sources {}
while {[gets $list_file line] >= 0} {
    set path [string trim $line]
    if {$path ne "" && ![string match "#*" $path]} {
        lappend sources [file normalize [file join $repo_dir $path]]
    }
}
close $list_file

foreach {unit top options} {
    rv32i_decoder  multicycle_decoder {-generic ENABLE_M=0}
    rv32im_decoder multicycle_decoder {-generic ENABLE_M=1}
    lsu            multicycle_lsu     {}
} {
    create_project -in_memory -part xc7z020clg400-1
    read_verilog -sv $sources
    synth_design -top $top -mode out_of_context {*}$options
    report_utilization -file ${unit}_utilization.rpt
    report_timing -from [all_inputs] -to [all_outputs] -delay_type max -max_paths 5 -file ${unit}_paths.rpt
    write_checkpoint -force ${unit}.dcp
    close_project
    puts "PASS: synthesized $unit"
}
