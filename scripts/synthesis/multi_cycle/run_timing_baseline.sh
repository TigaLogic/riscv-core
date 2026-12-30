#!/usr/bin/env bash
# Analysis only. Reuse an existing routed DCP; never source a new constraint.
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/multi_cycle}"
if (( $# == 0 )); then
    echo "Usage: $0 <routed.dcp> [<routed.dcp> ...]" >&2
    exit 2
fi
mkdir -p "$build_dir/step14_route"
root="$(mktemp -d "$build_dir/step14_route/review.XXXXXXXX")"
echo "Reports: $root"
run_analysis() {
    local dir="$1" script="$2" marker="$3" dcp="$4"
    mkdir "$dir"
    (
        cd "$dir"
        vivado -mode batch -source "$repo_dir/scripts/synthesis/multi_cycle/$script" -tclargs "$dcp" >output.log 2>&1 ||
            { tail -20 output.log; exit 1; }
        grep -q "^$marker:" output.log
        if grep -E '^(CRITICAL WARNING:|ERROR:)' output.log; then exit 1; fi
    )
}
for file in "$@"; do
    checkpoint="$(realpath -e "$file")"
    name="$(basename "$(dirname "$checkpoint")")"
    dest="$root/$name"
    echo "$checkpoint"
    run_analysis "$dest" analyze_rv32im_baseline.tcl BASELINE "$checkpoint"
    run_analysis "$dest/cones" analyze_rv32im_cones.tcl CONES "$checkpoint"
    for report in setup20 hold20 internal_setup20 internal_hold20; do
        test "$(grep -c '^Slack (' "$dest/$report.rpt")" -eq 20
    done
    test -s "$dest/cones/cones.tsv"
    test -s "$dest/probes.tsv"
done
