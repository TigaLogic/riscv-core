#!/usr/bin/env bash
# Seven XSim waveforms: WDB, WCFG, VCD, timing checks and a drawing for each.
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
mkdir -p "$build_dir/rv32im_waves"
cd "$(mktemp -d "$build_dir/rv32im_waves/run.XXXXXXXX")"
echo "Output: $PWD"
tools="$repo_dir/software/tests/pipeline5"
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/rtl.f"
sources+=("$repo_dir/verification/cores/pipeline5/tb/rv32i_pipeline_regression_tb.sv" "$repo_dir/verification/cores/pipeline5/tb/pipeline_view.sv")
python3 -B "$tools/pipeline_waves.py" prepare > prepare.log 2>&1 || { tail -5 prepare.log; exit 1; }
xvlog -sv -i "$repo_dir/verification/cores/pipeline5/assertions" "${sources[@]}" -log xvlog.log > /dev/null
xelab pipeline_view -debug typical -s view -log xelab.log > /dev/null
names=(flow forward load_use redirect mdu backpressure stop)
for i in "${!names[@]}"; do
    name="${names[$i]}"
    pass=0
    [[ "$name" == backpressure ]] && pass=2
    mkdir "$name"
    cd "$name"
    ln -s ../xsim.dir ../images.txt ../cases.json "../$name".* .
    xsim view -tclbatch "$repo_dir/scripts/regression/pipeline5/pipeline_view.tcl" -onerror quit -log simulation.log \
        -testplusarg REPLAY_PASS="$pass" -testplusarg REPLAY_CASE="$i" < /dev/null > /dev/null
    grep "^REPLAY: pass $pass case $i," simulation.log
    if grep -Ei '^[[:space:]]*(error|fatal|warning):' simulation.log; then exit 1; fi
    python3 -B "$tools/locate_mismatch.py" .
    for file in view.wdb waves.wcfg waves.vcd; do test -s "$file"; done
    cd ..
done
if grep -Ei '^[[:space:]]*(error|warning):' xvlog.log xelab.log; then exit 1; fi
python3 -B "$tools/pipeline_waves.py" check "${names[@]}"
