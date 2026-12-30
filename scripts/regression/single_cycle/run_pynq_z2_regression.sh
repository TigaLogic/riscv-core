#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/single_cycle}"
report_dir="$build_dir/reports/pynq_z2/logs"
mkdir -p "$build_dir/pynq_z2/regression" "$report_dir"
run_dir="$(mktemp -d "$build_dir/pynq_z2/regression/run.XXXXXXXX")"
echo "Regression output: $run_dir"

export RISCV_BUILD_DIR="$run_dir/tests"
modules=(imem pc fetch rf immgen alu decoder branch next_pc dmem lsu mdu rv32i rv32im_decoder rv32im)
failures=0
for simulator in tb xsim; do
    for module in "${modules[@]}"; do
        log="$run_dir/${module}_${simulator}.log"
        if timeout 180s bash "$repo_dir/scripts/simulation/single_cycle/run_${module}_${simulator}.sh" > "$log" 2>&1; then
            if summary="$(grep -E '^PASS: all [0-9]+ .* checks passed\.$' "$log")"; then
                printf '%s %s exit=0 %s\n' "$module" "$simulator" "$summary" | tee -a "$run_dir/summary.log"
                grep -E '^PASS: invalid_.* rejected$' "$log" >> "$run_dir/summary.log" || true
            else
                printf '%s %s missing completion marker\n' "$module" "$simulator" | tee -a "$run_dir/summary.log"
                failures=$((failures + 1))
            fi
        else
            rc=$?
            printf '%s %s exit=%d failed; see %s\n' "$module" "$simulator" "$rc" "$log" | tee -a "$run_dir/summary.log"
            failures=$((failures + 1))
        fi
    done
done
printf 'Regression failures: %d\n' "$failures" | tee -a "$run_dir/summary.log"
cp "$run_dir/summary.log" "$report_dir/regression_summary.txt"
test "$failures" -eq 0
