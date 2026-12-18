#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/mdu/logs"
budget_args=()
if [[ $# -gt 1 || ($# -eq 1 && ! $1 =~ ^[0-9]+([.][0-9]+)?$) ]]; then
    echo "Usage: $0 [max_delay_ns]" >&2
    exit 2
fi
if [[ $# -eq 1 ]]; then
    report_dir="$report_dir/budget_${1}ns"
    budget_args=(-tclargs "$1")
fi
mkdir -p "$arch_dir/build/mdu/synth" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/mdu/synth/run.XXXXXXXX")"
cd "$run_dir"
echo "Synthesis output: $run_dir"

if vivado -mode batch -source "$arch_dir/scripts/synth_mdu.tcl" \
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
