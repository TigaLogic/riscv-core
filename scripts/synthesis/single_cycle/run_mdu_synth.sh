#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/mdu/logs"
budget_args=()
if [[ $# -gt 1 || ($# -eq 1 && ! $1 =~ ^[0-9]+([.][0-9]+)?$) ]]; then
    echo "Usage: $0 [max_delay_ns]" >&2
    exit 2
fi
if [[ $# -eq 1 ]]; then
    report_dir="$report_dir/budget_${1}ns"
    budget_args=(-tclargs "$1")
fi
mkdir -p "$build_dir/mdu/synth" "$report_dir"
run_dir="$(mktemp -d "$build_dir/mdu/synth/run.XXXXXXXX")"
cd "$run_dir"
echo "Synthesis output: $run_dir"

if vivado -mode batch -source "$repo_dir/scripts/synthesis/single_cycle/synth_mdu.tcl" \
    -log vivado.log -journal vivado.jou "${budget_args[@]}"; then
    cp vivado.log "$report_dir/vivado_synth.txt"
else
    cp vivado.log "$report_dir/vivado_synth_failed.txt"
    exit 1
fi
grep -Fq 'synth_design completed successfully' vivado.log
test -s mdu_synth.dcp
for report in utilization timing_summary combinational_timing hardware_structure design_properties mul_timing mulh_timing mulhsu_timing mulhu_timing div_timing divu_timing rem_timing remu_timing; do
    test -s "$report.rpt"
    cp "$report.rpt" "$report_dir/$report.rpt"
done
test -s mdu_clock_budget.xdc
cp mdu_clock_budget.xdc "$report_dir/mdu_clock_budget.xdc"
