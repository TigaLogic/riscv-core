# Target specific routed cones where a hierarchy substring is ambiguous.
# Source in a clean directory with one Core or System DCP. Use endpoint data pins
# instead of CE/R to distinguish the arithmetic from its control path.
if {[llength $argv] != 1} {error "Expected a routed RV32IM System DCP"}
set_param general.maxThreads 4
open_checkpoint [file normalize [lindex $argv 0]]
set fd [open cones.tsv w]
puts $fd "group\tstart_pins\tend_pins\tslack_ns\tstart\tend"
proc pins {glob ref} {
    set cells [get_cells -hier -quiet -filter "NAME =~ $glob && REF_NAME =~ FD*"]
    if {![llength $cells]} {return {}}
    return [get_pins -quiet -of_objects $cells -filter "REF_PIN_NAME == $ref"]
}
proc cone {name start end} {
    global fd
    set slack NA
    set src -
    set dst -
    if {[llength $start] && [llength $end]} {
        set paths [get_timing_paths -quiet -from $start -to $end -delay_type max -max_paths 1]
        if {[llength $paths]} {
            set slack [get_property SLACK $paths]
            set src [get_property STARTPOINT_PIN $paths]
            set dst [get_property ENDPOINT_PIN $paths]
            report_timing -from $start -to $end -delay_type max -max_paths 1 -input_pins -file ${name}.rpt
        }
    }
    puts $fd [join [list $name [llength $start] [llength $end] $slack $src $dst] "\t"]
}
set aq [pins {*dp/a_reg*} C]
set bq [pins {*dp/b_reg*} C]
set alu [pins {*dp/aluout_reg*} D]
set upper {}
foreach pin $alu {
    if {[regexp {aluout_reg\[([0-9]+)\]} $pin -> idx] && $idx > 15} {lappend upper $pin}
}
set count {}
foreach pin $bq {
    if {[regexp {b_reg\[([0-4])\]} $pin]} {lappend count $pin}
}
cone a_to_alu $aq $alu
cone b_to_alu $bq $alu
cone shift_candidates $count $upper
cone operands_to_pc [concat $aq $bq] [pins {*pc_reg/pc_reg*} D]
cone saved_to_pc [pins {*dp/aluout_reg*} C] [pins {*pc_reg/pc_reg*} D]
cone saved_to_store [pins {*dp/aluout_reg*} C] [get_ports -quiet {retire*mem_wdata*}]
cone order_data [pins {*order_q_reg*} C] [pins {*order_q_reg*} D]
foreach {label pattern} {
    div {*div_unit/*} mul {*mdu/mul/*} control {*controller/state_reg*}
} {
    set cells [get_cells -hierarchical -quiet -filter "NAME =~ $pattern && (REF_NAME =~ FD* || REF_NAME == DSP48E1)"]
    cone ${label}_local $cells $cells
}
set dsp [get_cells -hierarchical -quiet -filter {REF_NAME == DSP48E1}]
set bram [get_cells -hierarchical -quiet -filter {REF_NAME == RAMB36E1 && NAME =~ dmem/*}]
cone mul_data [concat $aq $bq] [get_pins -of_objects $dsp -filter {REF_PIN_NAME =~ A* || REF_PIN_NAME =~ B*}]
cone dmem_data $bram [all_registers]
cone b_to_pc $bq [pins {*pc_reg/pc_reg*} CE]
cone aluout_to_ram [pins {*dp/aluout_reg*} C] $bram
cone rf_to_ab [get_cells -quiet -hierarchical -filter {REF_NAME =~ RAM* && NAME =~ *dp/rf/*}] [concat [pins {*dp/a_reg*} D] [pins {*dp/b_reg*} D]]
set div_q [pins {*div_unit/*} C]
cone div_data $div_q [pins {*div_unit/*} D]
cone shared_data [concat $aq $bq] [concat $alu [pins {*pc_reg/pc_reg*} D]]
cone mul_sum [pins {*mdu/mul/*} C] [pins {*mdu/mul/*} D]
set shifts [get_nets -hierarchical -quiet -filter {NAME =~ *alu* && (NAME =~ *sll* || NAME =~ *sra* || NAME =~ *srl* || NAME =~ *shift*)}]
puts "SHIFT_NAMES: [llength $shifts]"
if {[llength $shifts]} {
    report_timing -through $shifts -max_paths 1 -delay_type max -input_pins -file shift_named.rpt
}
close $fd
puts "CONES: [current_design]"
