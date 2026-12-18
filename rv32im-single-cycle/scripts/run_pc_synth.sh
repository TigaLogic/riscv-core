#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/program_counter/logs"
mkdir -p "$arch_dir/build/program_counter/synth" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/program_counter/synth/run.XXXXXXXX")"
cd "$run_dir"
echo "Synthesis output: $run_dir"

if vivado -mode batch -source "$arch_dir/scripts/synth_pc.tcl" \
    -log vivado.log -journal vivado.jou; then
    cp vivado.log "$report_dir/vivado_synth.txt"
else
    cp vivado.log "$report_dir/vivado_synth_failed.txt"
    exit 1
fi
grep -Fq 'synth_design completed successfully' vivado.log
test -s program_counter_synth.dcp
for report in utilization timing_summary design_properties; do
    test -s "$report.rpt"
    cp "$report.rpt" "$report_dir/$report.rpt"
done
