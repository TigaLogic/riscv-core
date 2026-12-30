# Standalone full local-memory system synthesis of the populated RV32I CPU.
set repo_dir [file normalize [file join [file dirname [info script]] ../../..]]
set image [file join $repo_dir software/tests/single_cycle/rv32i_core_test.hex]
read_verilog -sv [list \
    [file join $repo_dir rtl/common/packages/alu_op_pkg.sv] \
    [file join $repo_dir rtl/common/packages/imm_sel_pkg.sv] \
    [file join $repo_dir rtl/common/packages/decode_ctrl_pkg.sv] \
    [file join $repo_dir rtl/cores/rv32/single_cycle/core/core_status_pkg.sv] \
    [file join $repo_dir rtl/common/frontend/program_counter.sv] \
    [file join $repo_dir rtl/common/decoder/instruction_decoder.sv] \
    [file join $repo_dir rtl/common/register_file/register_file.sv] \
    [file join $repo_dir rtl/common/immediate/immediate_generator.sv] \
    [file join $repo_dir rtl/common/alu/alu.sv] \
    [file join $repo_dir rtl/cores/rv32/single_cycle/core/branch_unit.sv] \
    [file join $repo_dir rtl/cores/rv32/single_cycle/core/next_pc_logic.sv] \
    [file join $repo_dir rtl/common/lsu/load_store_unit.sv] \
    [file join $repo_dir rtl/cores/rv32/single_cycle/core/rv32i_core.sv] \
    [file join $repo_dir rtl/cores/rv32/single_cycle/memory/instruction_memory.sv] \
    [file join $repo_dir rtl/cores/rv32/single_cycle/memory/data_memory.sv] \
    [file join $repo_dir rtl/cores/rv32/single_cycle/top/rv32i_system_top.sv]]
read_mem $image

# An explicit period is a synthesis constraint. Without an argument,
# reproduce the original unconstrained synthesis and 10 ns analysis.
set constrained [expr {$argc == 1}]
if {$constrained} {
    set period_ns [lindex $argv 0]
    if {![string is double -strict $period_ns] || $period_ns <= 0} {
        error "Clock period must be a positive number of ns"
    }
    set xdc_file [open clock_constraint.xdc w]
    puts $xdc_file "create_clock -name core_clk -period $period_ns \[get_ports clk\]"
    close $xdc_file
    read_xdc clock_constraint.xdc
}
synth_design -top rv32i_system_top -part xc7z020clg400-1 -mode out_of_context \
    -generic [list IMEM_INIT_FILE=$image DMEM_BASE_ADDR=32'h00001000]

report_utilization -file utilization.rpt
report_utilization -hierarchical -file hierarchical_utilization.rpt
if {!$constrained} {
    report_timing_summary -report_unconstrained -file timing_unconstrained.rpt
    create_clock -name core_clk -period 10.000 [get_ports clk]
}
report_timing_summary -report_unconstrained -max_paths 5 -file timing_summary.rpt
report_timing -from [get_clocks core_clk] -to [get_clocks core_clk] -max_paths 5 -file critical_paths.rpt
check_timing -verbose -file check_timing.rpt
report_drc -checks [get_drc_checks LUTLP-1] -file combinational_loops.rpt
report_property [current_design] -file design_properties.rpt
write_checkpoint -force rv32i_core_synth.dcp
