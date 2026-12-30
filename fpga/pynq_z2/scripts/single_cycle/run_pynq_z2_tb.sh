#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pynq_z2/single_cycle}"
mode="${1:-iverilog}"
if [[ $mode != iverilog && $mode != xsim ]]; then
    echo "Usage: $0 [iverilog|xsim] [Clocking Wizard generated IP directory] [period_ns]" >&2
    exit 2
fi
if [[ $mode == xsim ]]; then
    ip_dir="$(realpath "${2:?Specify the generated Clocking Wizard IP directory}")"
    period="${3:-100}"
fi
report_dir="$build_dir/reports/pynq_z2/logs/$mode"
if [[ $mode == xsim ]]; then
    report_dir="$report_dir"_${period}ns
fi
mkdir -p "$build_dir/pynq_z2/$mode" "$report_dir"
run_dir="$(mktemp -d "$build_dir/pynq_z2/$mode/run.XXXXXXXX")"
cd "$run_dir"
cp "$repo_dir"/software/tests/single_cycle/pynq_z2_self_test{.hex,_expected.txt} .
echo "Board simulation: $run_dir"
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/single_cycle/rtl.f"
sources+=("$repo_dir/fpga/pynq_z2/rtl/single_cycle/pynq_z2_top.sv"
          "$repo_dir/verification/cores/single_cycle/tb/pynq_z2_top_tb.sv")
if [[ $mode == iverilog ]]; then
    iverilog -g2012 -Wall -s pynq_z2_top_tb -o pynq_z2_top_tb.vvp \
        "$repo_dir/verification/cores/single_cycle/tb/pynq_z2_clk_wiz_model.sv" "${sources[@]}" 2>&1 | tee compile.log
    vvp pynq_z2_top_tb.vvp +dump 2>&1 | tee sim.log
    test -s pynq_z2_top_tb.vcd
else
    vivado_root="$(dirname "$(dirname "$(realpath "$(command -v vivado)")")")"
    xvlog "$ip_dir/pynq_z2_clk_wiz.v" "$ip_dir/pynq_z2_clk_wiz_clk_wiz.v" "$vivado_root/data/verilog/src/glbl.v" -log ip_compile.log
    xvlog -sv "${sources[@]}" -log compile.log
    xelab work.pynq_z2_top_tb work.glbl -L unisims_ver -L unimacro_ver -L secureip \
        -debug typical -s pynq_z2_top_tb_sim -log elaborate.log
    xsim pynq_z2_top_tb_sim -tclbatch "$repo_dir/fpga/pynq_z2/scripts/single_cycle/pynq_z2_wave.tcl" \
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
