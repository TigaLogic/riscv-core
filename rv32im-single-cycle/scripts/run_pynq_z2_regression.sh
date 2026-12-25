#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
report_dir="$arch_dir/docs/experiments/pynq_z2/logs"
mkdir -p "$arch_dir/build/pynq_z2/regression" "$report_dir"
run_dir="$(mktemp -d "$arch_dir/build/pynq_z2/regression/run.XXXXXXXX")"
echo "Regression output: $run_dir"

# Run the existing scripts in an isolated copy so historical module evidence
# in the source tree remains intact.
mkdir -p "$run_dir/architecture" "$run_dir/common"
cp -r "$arch_dir/../common/rtl" "$run_dir/common/"
cp -r "$arch_dir/rtl" "$arch_dir/verification" "$arch_dir/scripts" "$run_dir/architecture/"
modules=(imem pc fetch rf immgen alu decoder branch next_pc dmem lsu mdu rv32i rv32im_decoder rv32im)
failures=0
for simulator in tb xsim; do
    for module in "${modules[@]}"; do
        log="$run_dir/${module}_${simulator}.log"
        if timeout 180s bash "$run_dir/architecture/scripts/run_${module}_${simulator}.sh" > "$log" 2>&1; then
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
