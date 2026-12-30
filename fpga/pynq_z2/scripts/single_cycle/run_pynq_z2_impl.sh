#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pynq_z2/single_cycle}"
freq_mhz="${1:-10}"
if [[ $# -gt 1 || ! $freq_mhz =~ ^[0-9]+([.][0-9]+)?$ ]]; then
    echo "Usage: $0 [cpu_frequency_mhz]" >&2
    exit 2
fi
mkdir -p "$build_dir/pynq_z2/implementation" "$build_dir/reports/pynq_z2/logs"
run_dir="$(mktemp -d "$build_dir/pynq_z2/implementation/run.${freq_mhz}MHz.XXXXXXXX")"
report_dir="$build_dir/reports/pynq_z2/logs/implementation_${freq_mhz}mhz"
mkdir -p "$report_dir"
cd "$run_dir"
echo "FPGA implementation output: $run_dir"
rc=0
vivado -mode batch -source "$repo_dir/fpga/pynq_z2/scripts/single_cycle/implement_pynq_z2.tcl" \
    -log vivado.log -journal vivado.jou -tclargs "$freq_mhz" || rc=$?
cp vivado.log "$report_dir/vivado.txt"
if [[ -f project/pynq_z2.runs/synth_1/runme.log ]]; then
    cp project/pynq_z2.runs/synth_1/runme.log "$report_dir/synthesis_run.txt"
fi
for report in clock_wizard synthesis_utilization synthesis_timing utilization hierarchical_utilization timing_summary setup_paths hold_paths check_timing drc methodology route_status clocks clock_utilization io exceptions cdc; do
    if [[ -f $report.rpt ]]; then
        cp "$report.rpt" "$report_dir/$report.rpt"
    fi
done
if [[ -f implementation_result.txt ]]; then
    cp implementation_result.txt "$report_dir/"
fi
if [[ $rc -eq 0 ]]; then
    test -s pynq_z2_top.bit
    sha256sum pynq_z2_top.bit > bitstream.sha256
    cp bitstream.sha256 "$report_dir/"
fi
exit "$rc"
