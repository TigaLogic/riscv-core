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

create_project -in_memory -part xc7z020clg400-1
read_verilog -sv $sources
set rom [file normalize smoke_imem.hex]
set ram [file normalize smoke_dmem.hex]
set enable_m [expr {$argv eq "rv32im"}]
set tops {rv32im_multicycle_core rv32im_multicycle_system}
if {$enable_m} {set tops [linsert $tops 0 multicycle_mdu]}
foreach top $tops {
    set generics {}
    if {$enable_m && $top ne "multicycle_mdu"} {lappend generics ENABLE_M=1}
    if {$top eq "rv32im_multicycle_system"} {
        # close_design may discard local image copies. Add them only here.
        read_mem [list $rom $ram]
        lappend generics IMEM_INIT_FILE=$rom DMEM_INIT_FILE=$ram
    }
    set options {}
    if {[llength $generics]} {set options [list -generic $generics]}
    synth_design -top $top -mode out_of_context {*}$options
    if {$enable_m} {
        set dsps [get_cells -hierarchical -filter {REF_NAME == DSP48E1}]
        puts "$top DSP48E1 count: [llength $dsps]"
        if {![llength $dsps]} {error "Missing multiplier in $top"}
    }
    if {$top eq "rv32im_multicycle_system"} {
        set brams [get_cells -hierarchical -filter {REF_NAME == RAMB36E1 || REF_NAME == RAMB18E1}]
        if {![llength $brams]} {error "No system BRAM inferred"}
        puts "System BRAM primitives: [llength $brams]"
    }
    create_clock -name cpu_clk -period 10.0 [get_ports clk]
    set_input_delay 0 -clock cpu_clk [get_ports -filter {DIRECTION == IN && NAME != clk}]
    set_output_delay 0 -clock cpu_clk [all_outputs]
    report_utilization -hierarchical -file ${top}_hierarchy.rpt
    report_utilization -file ${top}_utilization.rpt
    report_timing_summary -report_unconstrained -file ${top}_timing.rpt
    report_drc -checks [get_drc_checks LUTLP-1] -file ${top}_loops.rpt
    if {[llength [get_drc_violations -quiet]]} {
        error "Combinational loop in $top"
    }
    write_checkpoint -force ${top}.dcp
    puts "PASS: synthesized $top"
    close_design
}
