#!/usr/bin/env bash
# RV32IM synthesis (10 ns estimate), then a standalone 20 ns route of the system.
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/rv32im_synth"
cd "$(mktemp -d "$build_dir/rv32im_synth/run.XXXXXXXX")"
echo "Output: $PWD"
mkdir programs
(cd programs && python3 "$repo_dir/software/tests/pipeline5/rv32im_pipeline_mdu.py" images)
cp programs/imem.hex .
printf '80ff7f01\n@1fff\n12345678\n' > dmem.hex
vivado -mode batch -source "$repo_dir/scripts/synthesis/pipeline5/synth_rv32im_system.tcl" -notrace
grep -E '^(SYNTH|ROUTE|PASS)' vivado.log
[[ "$(grep -c '^SYNTH' vivado.log)" == 3 ]]
grep -q '^PASS: routed' vivado.log
if grep -E '^(ERROR|CRITICAL WARNING):' vivado.log; then exit 1; fi
