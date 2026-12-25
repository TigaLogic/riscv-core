# Reopen routed OOC checkpoints without modifying the implementation.
# Scope the endpoint census to the single CPU clock domain used in Lab 02.
if {![llength $argv]} {error "Expected one or more routed checkpoints"}
set_param general.maxThreads 4
foreach path $argv {
    set dcp [file normalize $path]
    cd [file dirname $dcp]
    open_checkpoint $dcp
    set regs [all_registers]
    set clocks [get_clocks]
    if {[llength $clocks] != 1 || ![llength $regs]} {error "Expected a single CPU clock"}
    set fd [open endpoints.tsv w]
    puts $fd "check\tscope\tfailing_endpoints\tworst_ns\ttotal_negative_ns"
    foreach delay {max min} {
        # One worst path per endpoint. The safety cap exceeds the endpoint
        # count of both tops; fail loudly if a later build exhausts it.
        set failures [get_timing_paths -quiet -delay_type $delay -slack_lesser_than 0 \
            -max_paths 20000 -nworst 1]
        if {[llength $failures] >= 20000} {error "Truncated endpoint census"}
        set bad [open ${delay}_violations.tsv w]
        puts $bad "slack_ns\tstart\tend"
        foreach path_obj $failures {
            puts $bad [join [list [get_property SLACK $path_obj] \
                [get_property STARTPOINT_PIN $path_obj] [get_property ENDPOINT_PIN $path_obj]] "\t"]
        }
        close $bad
        foreach scope {all internal} {
            set options {}
            if {$scope eq "internal"} {set options [list -from $regs -to $regs]}
            set worst [get_timing_paths -delay_type $delay -max_paths 1 {*}$options]
            if {![llength $worst]} {error "No $delay path found for $scope"}
            set slack [get_property SLACK $worst]
            if {$scope eq "internal"} {
                set paths [get_timing_paths -quiet -delay_type $delay -max_paths 20000 \
                    -nworst 1 -slack_lesser_than 0 {*}$options]
            } else {
                set paths $failures
            }
            set total 0.0
            foreach p $paths {set total [expr {$total + [get_property SLACK $p]}]}
            puts $fd [format "%s\t%s\t%d\t%.3f\t%.3f" $delay $scope [llength $paths] $slack $total]
        }
    }
    close $fd
    report_timing -delay_type min -from $regs -to $regs -max_paths 5 -input_pins -file internal_hold.rpt
    puts "CHECKED: $dcp"
    close_design
}
