#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
period_ns="${1:-125}"
variant="${2:-rv32im}"
if [[ $# -gt 2 || ! $period_ns =~ ^[0-9]+([.][0-9]+)?$ || ( $variant != rv32i && $variant != rv32im ) ]]; then
    echo "Usage: $0 [clock_period_ns] [rv32i|rv32im]" >&2
    exit 2
fi

report_dir="$arch_dir/docs/experiments/rv32im_core/logs/synth_${variant}_${period_ns}ns"
mkdir -p "$arch_dir/build/rv32im_core/synth" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/rv32im_core/synth/run.XXXXXXXX")"
cd "$run_dir"
echo "Synthesis output: $run_dir"
if vivado -mode batch -source "$arch_dir/scripts/synth_rv32im.tcl" \
    -log vivado.log -journal vivado.jou -tclargs "$period_ns" "$variant"; then
    cp vivado.log "$report_dir/vivado_synth.txt"
else
    cp vivado.log "$report_dir/vivado_synth_failed.txt"
    exit 1
fi
grep -Fq 'synth_design completed successfully' vivado.log
test -s system_synth.dcp
for report in utilization hierarchical_utilization timing_summary critical_paths check_timing combinational_loops design_properties; do
    test -s "$report.rpt"
    cp "$report.rpt" "$report_dir/$report.rpt"
done
test -s clock_constraint.xdc
cp clock_constraint.xdc "$report_dir/clock_constraint.xdc"
