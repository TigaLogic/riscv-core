# Compare the three step counts at the 20 ns target and at 10 ns.
set repo_dir [file normalize [file join [file dirname [info script]] .. .. ..]]
create_project -in_memory -part xc7z020clg400-1
foreach path [split [string trim [read [open $repo_dir/configs/pipeline5/divider_restoring.f]]] "\n"] {
    read_verilog -sv $repo_dir/$path
}
foreach steps {1 2 4} {
    foreach period {20.0 10.0} {
        set tag steps${steps}_[expr {int($period)}]ns
        # Constrain before synthesis so mapping sees the period.
        set xdc [open $tag.xdc w]
        puts $xdc "create_clock -name cpu_clk -period $period \[get_ports clk\]"
        puts $xdc {set_input_delay 0 -clock cpu_clk [get_ports -filter {DIRECTION == IN && NAME != clk}]}
        puts $xdc {set_output_delay 0 -clock cpu_clk [all_outputs]}
        close $xdc
        read_xdc $tag.xdc
        synth_design -top divider_restoring -mode out_of_context -generic STEPS=$steps
        report_utilization -file ${tag}_utilization.rpt
        report_timing_summary -file ${tag}_timing.rpt
        report_timing -max_paths 5 -file ${tag}_paths.rpt
        report_drc -checks [get_drc_checks LUTLP-1] -file ${tag}_loops.rpt
        if {[llength [get_drc_violations -quiet]]} {error "Combinational loop"}
        set path [get_timing_paths -setup -max_paths 1]
        puts "SYNTH: STEPS=$steps period=$period WNS=[get_property SLACK $path] delay=[get_property DATAPATH_DELAY $path] levels=[get_property LOGIC_LEVELS $path] [get_property STARTPOINT_PIN $path] -> [get_property ENDPOINT_PIN $path]"
        close_design
        remove_files [get_files $tag.xdc]
    }
}
