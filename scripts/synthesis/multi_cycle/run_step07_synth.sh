#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/multi_cycle}"
isa="${1:-rv32i}"
images="$(bash "$repo_dir/software/tools/multi_cycle/build_step07_smoke.sh" "$isa")"
# Vivado may remove local read_mem files when it closes the in-memory design.
mkdir "$images/synth"
cd "$images/synth"
cp ../smoke_{imem,dmem}.hex .
echo "Output: $PWD"
vivado -mode batch -source "$repo_dir/scripts/synthesis/multi_cycle/synth_rv32i.tcl" -tclargs "$isa"
if grep -E '^(ERROR:|CRITICAL WARNING:)' vivado.log; then exit 1; fi
tops=(rv32im_multicycle_core rv32im_multicycle_system)
if [[ "$isa" == rv32im ]]; then tops+=(multicycle_mdu); fi
for top in "${tops[@]}"; do
    grep -Fxq "PASS: synthesized $top" vivado.log
    test -s "$top.dcp"
    for kind in hierarchy utilization timing loops; do
        test -s "${top}_$kind.rpt"
    done
done
echo "PASS: $isa OOC synthesis and loop checks"
