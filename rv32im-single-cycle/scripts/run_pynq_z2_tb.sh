#!/usr/bin/env bash
set -euo pipefail
arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mode="${1:-iverilog}"
if [[ $mode != iverilog && $mode != xsim ]]; then
    echo "Usage: $0 [iverilog|xsim] [Clocking Wizard generated IP directory] [period_ns]" >&2
    exit 2
fi
if [[ $mode == xsim ]]; then
    ip_dir="$(realpath "${2:?Specify the generated Clocking Wizard IP directory}")"
    period="${3:-100}"
fi
report_dir="$arch_dir/docs/experiments/pynq_z2/logs/$mode"
if [[ $mode == xsim ]]; then
    report_dir="$report_dir"_${period}ns
fi
mkdir -p "$arch_dir/build/pynq_z2/$mode" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/pynq_z2/$mode/run.XXXXXXXX")"
cd "$run_dir"
cp "$arch_dir"/verification/programs/pynq_z2_self_test{.hex,_expected.txt} .
echo "Board simulation: $run_dir"
sources=(
    "$arch_dir"/../common/rtl/{alu_op_pkg,imm_sel_pkg}.sv
    "$arch_dir"/rtl/core/{mdu_op_pkg,decode_ctrl_pkg,core_status_pkg}.sv
    "$arch_dir"/../common/rtl/{register_file,immediate_generator,alu}.sv
    "$arch_dir"/rtl/core/{program_counter,instruction_decoder,rv32im_instruction_decoder,mdu,branch_unit,next_pc_logic,load_store_unit,rv32im_core}.sv
    "$arch_dir"/rtl/memory/{instruction_memory,data_memory}.sv
    "$arch_dir"/rtl/top/{rv32im_system_top,pynq_z2_top}.sv
    "$arch_dir"/verification/tb/pynq_z2_top_tb.sv
)
if [[ $mode == iverilog ]]; then
    iverilog -g2012 -Wall -s pynq_z2_top_tb -o pynq_z2_top_tb.vvp \
        "$arch_dir/verification/tb/pynq_z2_clk_wiz_model.sv" "${sources[@]}" 2>&1 | tee compile.log
    vvp pynq_z2_top_tb.vvp +dump 2>&1 | tee sim.log
    test -s pynq_z2_top_tb.vcd
else
    vivado_root="$(dirname "$(dirname "$(realpath "$(command -v vivado)")")")"
    xvlog "$ip_dir/pynq_z2_clk_wiz.v" "$ip_dir/pynq_z2_clk_wiz_clk_wiz.v" "$vivado_root/data/verilog/src/glbl.v" -log ip_compile.log
    xvlog -sv "${sources[@]}" -log compile.log
    xelab work.pynq_z2_top_tb work.glbl -L unisims_ver -L unimacro_ver -L secureip \
        -debug typical -s pynq_z2_top_tb_sim -log elaborate.log
    xsim pynq_z2_top_tb_sim -tclbatch "$arch_dir/scripts/pynq_z2_wave.tcl" \
        -wdb pynq_z2_top_tb.wdb -testplusarg "period=$period" -onerror quit -onfinish stop -log sim.log
    test -s pynq_z2_top_tb.wdb
    test -s pynq_z2_top_tb.wcfg
fi
grep -Eq '^PASS: all [0-9]+ PYNQ-Z2 board checks passed\.$' sim.log
test "$(grep -c '^TRACE ' sim.log)" -eq 392
for log in compile sim ip_compile elaborate; do
    if [[ -f $log.log ]]; then
        cp "$log.log" "$report_dir/$log.txt"
    fi
done
