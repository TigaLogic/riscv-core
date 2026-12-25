#!/usr/bin/env bash
# Compare the current Core with commit 6333517 (D1) on every cycle using XSim.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
arch_dir="$(cd "$here/../../../../.." && pwd)"
mkdir -p "$arch_dir/build/fault_capture"
out="$(mktemp -d "$arch_dir/build/fault_capture/run.XXXXXXXX")"
echo "Output: $out"
for module in rv32im_multicycle_core control_unit; do
    git -C "$arch_dir" show "6333517:./rtl/core/$module.sv" |
        sed -E 's/\b(rv32im_multicycle_core|control_unit)\b/\1_d1/' > "$out/${module}_d1.sv"
done
sources=()
while IFS= read -r path; do sources+=("$arch_dir/$path"); done < "$arch_dir/scripts/rtl.f"
cd "$out"
xvlog -sv "${sources[@]}" ./*_d1.sv "$here/lockstep_tb.sv" > xvlog.log
xelab lockstep_tb -s lockstep > xelab.log
xsim lockstep -R > xsim.log
grep -E 'LOCKSTEP|cause ' xsim.log
grep -Fx 'PASS: lockstep' xsim.log
