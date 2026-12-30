# Worst paths with bits of one register or memory merged, so that a single
# logic cone cannot fill the list. Needs an open routed design.
proc report_path_groups {delay_type file} {
    set seen [dict create]
    foreach path [get_timing_paths -delay_type $delay_type -max_paths 20000 -nworst 1] {
        set key {}
        foreach point {STARTPOINT_PIN ENDPOINT_PIN} {
            set cell [get_property PARENT_CELL [get_property $point $path]]
            regsub -all {(_reg)?(\[[0-9]+\]|_[0-9]+)*(_i_[0-9]+)?(__[0-9]+)?(_rep)?(/(RAM|DP|SP)[A-Z0-9_]*)?$} $cell {} cell
            lappend key $cell
        }
        if {![dict exists $seen $key]} {
            dict set seen $key [format "%7.3f %7.3f %3d  %s -> %s" [get_property SLACK $path] \
                [get_property DATAPATH_DELAY $path] [get_property LOGIC_LEVELS $path] {*}$key]
        }
        if {[dict size $seen] == 20} break
    }
    set out [open $file w]
    puts $out "  slack   delay levels  source -> destination ($delay_type, ns)"
    foreach line [dict values $seen] {puts $out $line}
    close $out
}
