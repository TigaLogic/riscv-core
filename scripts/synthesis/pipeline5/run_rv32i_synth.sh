#!/usr/bin/env bash
# Standalone synthesis with a 10 ns estimate. Missing the period is reported, not fatal.
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/rv32i_synth"
cd "$(mktemp -d "$build_dir/rv32i_synth/run.XXXXXXXX")"
echo "Output: $PWD"
mkdir programs
(cd programs && python3 "$repo_dir/software/tests/pipeline5/rv32i_pipeline_regression.py" images)
# All regression words, so no instruction bit is a constant.
cp programs/imem.hex .
printf '80ff7f01\n@1fff\n12345678\n' > dmem.hex
vivado -mode batch -source "$repo_dir/scripts/synthesis/pipeline5/synth_rv32i_system.tcl" -notrace
grep -E '^PASS: synthesized' vivado.log
[[ "$(grep -c '^PASS: synthesized' vivado.log)" == 3 ]]
if grep -E '^(ERROR|CRITICAL WARNING):' vivado.log; then exit 1; fi
