#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/immediate_generator/logs"
mkdir -p "$build_dir/immediate_generator/synth" "$report_dir"
run_dir="$(mktemp -d "$build_dir/immediate_generator/synth/run.XXXXXXXX")"
cd "$run_dir"
echo "Synthesis output: $run_dir"

if vivado -mode batch -source "$repo_dir/scripts/synthesis/single_cycle/synth_immgen.tcl" \
    -log vivado.log -journal vivado.jou; then
    cp vivado.log "$report_dir/vivado_synth.txt"
else
    cp vivado.log "$report_dir/vivado_synth_failed.txt"
    exit 1
fi
grep -Fq 'synth_design completed successfully' vivado.log
test -s immediate_generator_synth.dcp
for report in utilization timing_summary design_properties; do
    test -s "$report.rpt"
    cp "$report.rpt" "$report_dir/$report.rpt"
done
