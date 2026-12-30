#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/rv32i_core/logs"
clock_args=()
reports=(utilization hierarchical_utilization timing_summary critical_paths check_timing combinational_loops design_properties)
if [[ $# -gt 1 || ($# -eq 1 && ! $1 =~ ^[0-9]+([.][0-9]+)?$) ]]; then
    echo "Usage: $0 [clock_period_ns]" >&2
    exit 2
fi
if [[ $# -eq 1 ]]; then
    report_dir="$report_dir/clock_${1}ns"
    clock_args=(-tclargs "$1")
else
    reports+=(timing_unconstrained)
fi
mkdir -p "$build_dir/rv32i_core/synth" "$report_dir"
run_dir="$(mktemp -d "$build_dir/rv32i_core/synth/run.XXXXXXXX")"
cd "$run_dir"
echo "Synthesis output: $run_dir"

if vivado -mode batch -source "$repo_dir/scripts/synthesis/single_cycle/synth_rv32i.tcl" \
    -log vivado.log -journal vivado.jou "${clock_args[@]}"; then
    cp vivado.log "$report_dir/vivado_synth.txt"
else
    cp vivado.log "$report_dir/vivado_synth_failed.txt"
    exit 1
fi
grep -Fq 'synth_design completed successfully' vivado.log
test -s rv32i_core_synth.dcp
for report in "${reports[@]}"; do
    test -s "$report.rpt"
    cp "$report.rpt" "$report_dir/$report.rpt"
done
if [[ $# -eq 1 ]]; then
    test -s clock_constraint.xdc
    cp clock_constraint.xdc "$report_dir/clock_constraint.xdc"
fi
