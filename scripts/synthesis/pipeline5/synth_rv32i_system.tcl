# Run in an isolated build directory containing imem.hex and dmem.hex.
set repo_dir [file normalize [file join [file dirname [info script]] .. .. ..]]
set sources {}
foreach path [split [string trim [read [open $repo_dir/configs/pipeline5/rtl.f]]] "\n"] {
    lappend sources [file normalize $repo_dir/$path]
}
create_project -in_memory -part xc7z020clg400-1
read_verilog -sv $sources
foreach top {instruction_memory_adapter rv32im_pipeline_core rv32im_pipeline_system} {
    set options {}
    # close_design deletes local images, so give each top its own copies.
    set rom [file normalize ${top}_imem.hex]
    set ram [file normalize ${top}_dmem.hex]
    file copy imem.hex $rom
    file copy dmem.hex $ram
    if {$top ne "rv32im_pipeline_core"} {read_mem [list $rom $ram]}
    if {$top eq "instruction_memory_adapter"} {set options [list -generic INIT_FILE=$rom]}
    if {$top eq "rv32im_pipeline_system"} {
        set options [list -generic [list IMEM_INIT_FILE=$rom DMEM_INIT_FILE=$ram]]
    }
    synth_design -top $top -mode out_of_context {*}$options
    set brams [get_cells -hierarchical -filter {REF_NAME == RAMB36E1 || REF_NAME == RAMB18E1}]
    puts "$top BRAM primitives: [llength $brams]"
    if {$top ne "rv32im_pipeline_core" && ![llength $brams]} {error "No BRAM inferred in $top"}
    set latches [get_cells -hierarchical -filter {REF_NAME =~ LD*}]
    if {[llength $latches]} {error "Latches in $top"}
    create_clock -name cpu_clk -period 10.0 [get_ports clk]
    set_input_delay 0 -clock cpu_clk [get_ports -filter {DIRECTION == IN && NAME != clk}]
    set_output_delay 0 -clock cpu_clk [all_outputs]
    report_utilization -file ${top}_utilization.rpt
    report_utilization -hierarchical -file ${top}_hierarchy.rpt
    report_timing_summary -report_unconstrained -file ${top}_timing.rpt
    report_timing -max_paths 10 -unique_pins -file ${top}_paths.rpt
    report_drc -checks [get_drc_checks LUTLP-1] -file ${top}_loops.rpt
    if {[llength [get_drc_violations -quiet]]} {error "Combinational loop in $top"}
    set worst [get_timing_paths -setup -max_paths 1]
    puts "PASS: synthesized $top, WNS [get_property SLACK $worst] ns at 10 ns"
    close_design
}
