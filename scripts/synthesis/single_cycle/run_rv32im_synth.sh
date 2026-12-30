#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
period_ns="${1:-125}"
variant="${2:-rv32im}"
if [[ $# -gt 2 || ! $period_ns =~ ^[0-9]+([.][0-9]+)?$ || ( $variant != rv32i && $variant != rv32im ) ]]; then
    echo "Usage: $0 [clock_period_ns] [rv32i|rv32im]" >&2
    exit 2
fi

report_dir="$build_dir/reports/rv32im_core/logs/synth_${variant}_${period_ns}ns"
mkdir -p "$build_dir/rv32im_core/synth" "$report_dir"
run_dir="$(mktemp -d "$build_dir/rv32im_core/synth/run.XXXXXXXX")"
cd "$run_dir"
echo "Synthesis output: $run_dir"
if vivado -mode batch -source "$repo_dir/scripts/synthesis/single_cycle/synth_rv32im.tcl" \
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
