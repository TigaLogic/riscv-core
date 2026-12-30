# OOC at the default depths. Use a fully populated ROM so every address
# and data bit contributes to the inferred memory.
set repo_dir [file normalize [file join [file dirname [info script]] ../../..]]
set image [file normalize imem.mem]
set fd [open $image w]
set value 0x12345678
for {set i 0} {$i < 8192} {incr i} {
    set value [expr {(1664525 * $value + 1013904223) & 0xffffffff}]
    puts $fd [format %08x $value]
}
close $fd

foreach kind {instruction data} {
    set top synchronous_${kind}_memory
    create_project -in_memory -part xc7z020clg400-1
    read_verilog -sv [list [file join $repo_dir rtl/cores/rv32/multi_cycle/core/control_pkg.sv] \
                           [file join $repo_dir rtl/common/memory/$top.sv]]
    set options {}
    if {$kind eq "instruction"} {
        read_mem $image
        set options [list -generic INIT_FILE=$image]
    }
    synth_design -top $top -mode out_of_context {*}$options
    create_clock -name mem_clk -period 10.0 [get_ports clk]
    # Ideal external registers on this clock, zero external data delay.
    set_input_delay 0 -clock mem_clk [get_ports -filter {DIRECTION == IN && NAME != clk}]
    set_output_delay 0 -clock mem_clk [all_outputs]
    report_utilization -file ${top}_utilization.rpt
    report_timing_summary -report_unconstrained -file ${top}_timing.rpt
    set brams [get_cells -hierarchical -filter {REF_NAME == RAMB36E1 || REF_NAME == RAMB18E1}]
    if {![llength $brams]} { error "$top: no block RAM inferred" }
    foreach ram $brams {
        if {[get_property DOA_REG $ram] || [get_property DOB_REG $ram]} {
            error "$top: extra BRAM output register on $ram"
        }
    }
    report_property [lindex $brams 0] -file ${top}_primitive.rpt
    write_verilog -force -mode funcsim ${top}_funcsim.v
    write_checkpoint -force ${top}.dcp
    puts "PASS: $top [llength $brams] BRAM primitives"
    close_project
}
