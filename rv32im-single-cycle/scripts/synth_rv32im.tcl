# Compare both core variants with the identical populated instruction image,
# memory parameters, device and pre-synthesis clock constraint.
set arch_dir [file normalize [file join [file dirname [info script]] ..]]
set image [file join $arch_dir verification programs rv32im_core_test.hex]
set period_ns [lindex $argv 0]
set variant [lindex $argv 1]
if {![string is double -strict $period_ns] || $period_ns <= 0} {
    error "Clock period must be a positive number of ns"
}
if {$variant ni {rv32i rv32im}} {
    error "Expected rv32i or rv32im"
}
read_verilog -sv [list \
    [file join $arch_dir .. common rtl alu_op_pkg.sv] \
    [file join $arch_dir rtl core mdu_op_pkg.sv] \
    [file join $arch_dir .. common rtl imm_sel_pkg.sv] \
    [file join $arch_dir rtl core decode_ctrl_pkg.sv] \
    [file join $arch_dir rtl core core_status_pkg.sv] \
    [file join $arch_dir rtl core program_counter.sv] \
    [file join $arch_dir rtl core instruction_decoder.sv] \
    [file join $arch_dir rtl core rv32im_instruction_decoder.sv] \
    [file join $arch_dir .. common rtl register_file.sv] \
    [file join $arch_dir .. common rtl immediate_generator.sv] \
    [file join $arch_dir .. common rtl alu.sv] \
    [file join $arch_dir rtl core mdu.sv] \
    [file join $arch_dir rtl core branch_unit.sv] \
    [file join $arch_dir rtl core next_pc_logic.sv] \
    [file join $arch_dir rtl core load_store_unit.sv] \
    [file join $arch_dir rtl core rv32i_core.sv] \
    [file join $arch_dir rtl core rv32im_core.sv] \
    [file join $arch_dir rtl memory instruction_memory.sv] \
    [file join $arch_dir rtl memory data_memory.sv] \
    [file join $arch_dir rtl top rv32i_system_top.sv] \
    [file join $arch_dir rtl top rv32im_system_top.sv]]
read_mem $image
set xdc_file [open clock_constraint.xdc w]
puts $xdc_file "create_clock -name core_clk -period $period_ns \[get_ports clk\]"
close $xdc_file
read_xdc clock_constraint.xdc
synth_design -top ${variant}_system_top -part xc7z020clg400-1 -mode out_of_context \
    -generic [list IMEM_INIT_FILE=$image DMEM_BASE_ADDR=32'h00001000]

report_utilization -file utilization.rpt
report_utilization -hierarchical -file hierarchical_utilization.rpt
report_timing_summary -report_unconstrained -max_paths 5 -file timing_summary.rpt
report_timing -from [get_clocks core_clk] -to [get_clocks core_clk] -max_paths 5 -file critical_paths.rpt
check_timing -verbose -file check_timing.rpt
report_drc -checks [get_drc_checks LUTLP-1] -file combinational_loops.rpt
report_property [current_design] -file design_properties.rpt
write_checkpoint -force system_synth.dcp
