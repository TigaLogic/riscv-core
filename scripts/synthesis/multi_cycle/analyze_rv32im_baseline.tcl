# Stage A/B only. Run in a new build directory and leave the DCP untouched.
if {[llength $argv] != 1} {error "Expected one routed RV32IM DCP"}
set_param general.maxThreads 4
open_checkpoint [file normalize [lindex $argv 0]]
set regs [all_registers]
report_timing_summary -delay_type min_max -report_unconstrained -file summary.rpt
foreach {delay label} {max setup min hold} {
    report_timing -delay_type $delay -max_paths 20 -nworst 1 -input_pins -file ${label}20.rpt
    report_timing -delay_type $delay -max_paths 20 -nworst 1 -from $regs -to $regs \
        -input_pins -file internal_${label}20.rpt
}
report_utilization -file utilization.rpt
report_clocks -file clocks.rpt
report_high_fanout_nets -max_nets 30 -file fanout.rpt
report_route_status -file route.rpt
report_drc -file drc.rpt
check_timing -verbose -file checks.rpt

# Use post-route object names only as search hints. A zero-match query is
# recorded as unavailable rather than interpreted as positive slack.
set out [open probes.tsv w]
puts $out "group\tobjects\tslack_ns\tstart\tend"
proc probe {label direction objects} {
    global out
    set n [llength $objects]
    if {$n > 0} {
        set paths [get_timing_paths -quiet -delay_type max -max_paths 1 $direction $objects]
        if {[llength $paths]} {
            puts $out [join [list $label $n [get_property SLACK $paths] \
                [get_property STARTPOINT_PIN $paths] [get_property ENDPOINT_PIN $paths]] "\t"]
            report_timing -delay_type max -max_paths 1 -input_pins $direction $objects -file ${label}.rpt
            return
        }
    }
    puts $out "$label\t$n\tNA\t-\t-"
}
set nets [get_nets -hierarchical]
foreach {label glob} {
    alu_a {*alu_a*} alu_b {*alu_b*} alu_op {*alu_op*}
    shift {*shift*} branch {*branch_taken*} decode {*decoded*}
    range {*data_valid*} align {*data_misalign*} lsu {*dmem_en*}
    grants {*retire_valid*} fault {*fault_info_reg*} state {*state_reg*}
    memory_control {*mem_reg*} ctrl {*ctrl*} reset {*rst_n*}
} {
    probe $label -through [filter $nets "NAME =~ $glob"]
}
foreach {label glob} {
    rf_read {*/rf/*} rf_write {*/rf/*} div_feedback {*div_unit/*}
    mul_feedback {*mdu/mul/*} pc_input {*/pc_reg/*} ir_source {*instr_reg*}
    fault_capture {*fault_info_reg*} counter {*order_q_reg*}
    aluout_capture {*aluout_reg*} operands {*a_reg*} memory_capture {*mdr_reg*}
} {
    set subset [filter $regs "NAME =~ $glob"]
    if {$label eq "rf_read"} {
        set subset [get_cells -quiet -hierarchical -filter {NAME =~ */rf/* && REF_NAME =~ RAM*}]
    }
    set direction [expr {$label in {rf_read ir_source} ? "-from" : "-to"}]
    probe $label $direction $subset
}
foreach prim {DSP48E1 RAMB36E1 RAMB18E1} {
    set cells [get_cells -quiet -hierarchical -filter "REF_NAME == $prim"]
    probe ${prim}_in -to $cells
    probe ${prim}_out -from $cells
    foreach c $cells {
        if {$prim eq "DSP48E1"} {
            puts "DSP_CONFIG: $c AREG=[get_property AREG $c] BREG=[get_property BREG $c] MREG=[get_property MREG $c] PREG=[get_property PREG $c]"
        } else {
            puts "BRAM_CONFIG: $c [get_property READ_WIDTH_A $c] [get_property WRITE_WIDTH_A $c] [get_property WRITE_MODE_A $c] [get_property DOA_REG $c]"
        }
    }
}
close $out
puts "BASELINE: [current_design] [get_property PART [current_design]] [get_property PERIOD [get_clocks cpu_clk]] ns"
