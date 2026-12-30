#!/usr/bin/env bash
# Compare the current Core with commit 6333517 (D1) on every cycle using XSim.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_dir="$(git -C "$here" rev-parse --show-toplevel)"
mkdir -p "$repo_dir/build/multi_cycle/fault_capture"
out="$(mktemp -d "$repo_dir/build/multi_cycle/fault_capture/run.XXXXXXXX")"
echo "Output: $out"
for module in rv32im_multicycle_core control_unit; do
    git -C "$repo_dir" show "6333517:rv32im-multi-cycle/rtl/core/$module.sv" |
        sed -E 's/\b(rv32im_multicycle_core|control_unit)\b/\1_d1/' > "$out/${module}_d1.sv"
done
sources=()
while IFS= read -r path; do sources+=("$repo_dir/$path"); done < "$repo_dir/configs/multi_cycle/rtl.f"
cd "$out"
xvlog -sv "${sources[@]}" ./*_d1.sv "$here/lockstep_tb.sv" > xvlog.log
xelab lockstep_tb -s lockstep > xelab.log
xsim lockstep -R > xsim.log
grep -E 'LOCKSTEP|cause ' xsim.log
grep -Fx 'PASS: lockstep' xsim.log
