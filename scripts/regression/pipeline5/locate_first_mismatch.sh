#!/usr/bin/env bash
# Locate the first difference in an RV32IM run, then replay that program alone.
# Usage: locate_first_mismatch.sh RUN_DIR
#        locate_first_mismatch.sh RUN_DIR PASS CASE   (replay without a failure)
# RUN_DIR is an output directory of run_rv32im_{mdu,hazards,random}.sh.
set -euo pipefail
[[ $# == 1 || $# == 3 ]] || { sed -n '2,5s/^# //p' "$0" >&2; exit 2; }
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pipeline5}"
run="$(realpath -e "$1")"
tools="$repo_dir/software/tests/pipeline5"
images=1
[[ "$run" == */rv32im_mdu/* ]] && images=0
from="$run"
if [[ $# == 1 ]]; then
    status=0
    for sim in iverilog xsim; do
        [[ -s "$run/$sim/cases.json" && -e "$run/$sim/trace.txt" ]] || continue
        from="$run/$sim"
        python3 -B "$tools/locate_mismatch.py" "$from" || { status=1; break; }
    done
    (( status )) || exit 0
    read -r pass case < <(python3 -c 'import json,sys; m=json.load(open(sys.argv[1])); print(m["pass"],m["case"])' \
        "$from/first_mismatch.json")
else
    from="$run/iverilog"
    pass=$2
    case=$3
fi
mkdir -p "$build_dir/first_mismatch"
out="$(mktemp -d "$build_dir/first_mismatch/run.XXXXXXXX")"
echo "Replay of pass $pass case $case: $out"
sources=()
while IFS= read -r path; do
    sources+=("$repo_dir/$path")
done < "$repo_dir/configs/pipeline5/rtl.f"
sources+=("$repo_dir/verification/cores/pipeline5/tb/rv32i_pipeline_regression_tb.sv" "$repo_dir/verification/cores/pipeline5/tb/pipeline_view.sv")
checks="$repo_dir/verification/cores/pipeline5/assertions"
name="$(python3 -c 'import json,sys; print("\n".join(json.load(open(sys.argv[1]))))' "$from/cases.json" |
    sed -n "$((case + 1))p")"
[[ -n "$name" && "$pass" == [0-3] ]] || { echo "No pass $pass case $case in $from"; exit 2; }
for sim in iverilog xsim; do
    mkdir "$out/$sim"
    cd "$out/$sim"
    ln -s "$from/images.txt" "$from/cases.json" "$from/$name".* .
    if [[ "$sim" == iverilog ]]; then
        # Same stalls, one program. This also gives the time for the marker.
        iverilog -g2012 -I "$checks" -DVIEW_DATA_IMAGE=$images -s pipeline_view -o test.vvp "${sources[@]}"
        vvp test.vvp +REPLAY_PASS="$pass" +REPLAY_CASE="$case" > simulation.log 2>&1 || true
    else
        xvlog -sv -i "$checks" -d VIEW_DATA_IMAGE=$images "${sources[@]}" > xvlog.out
        xelab pipeline_view -debug typical -s view > xelab.out
        # Leave WDB, WCFG and VCD even when the program ends in $fatal.
        xsim view -tclbatch "$repo_dir/scripts/regression/pipeline5/pipeline_view.tcl" -onerror quit -log simulation.log \
            -testplusarg REPLAY_PASS="$pass" -testplusarg REPLAY_CASE="$case" < /dev/null > xsim.out || true
        for file in view.wdb waves.wcfg waves.vcd; do test -s "$file"; done
    fi
    python3 -B "$tools/locate_mismatch.py" . > report.txt && found=0 || found=1
    if [[ $# == 3 ]]; then
        grep -E '^REPLAY|^FATAL|^Fatal' simulation.log
        (( ! found )) || cat report.txt
        continue
    fi
    # The replay must fail at the same instruction and field. If it does not,
    # the sources changed since the run, or its logs did.
    (( found )) || { echo "$sim replay finds no difference: were the sources or logs changed?"; exit 1; }
    python3 - "$from/first_mismatch.json" first_mismatch.json "$sim" <<'PY' || exit 1
import json, sys
a, b = (json.load(open(path)) for path in sys.argv[1:3])
keys = "pass case event field expected actual".split()
if [a[k] for k in keys] != [b[k] for k in keys]:
    raise SystemExit(f"{sys.argv[3]} replay differs: {b}")
print(f"{sys.argv[3]} reproduces it at {b['time_ps']/1000:g} ns")
PY
    WAVE_MARKER="$(python3 -c 'import json; print(json.load(open("first_mismatch.json"))["time_ps"])')"
    export WAVE_MARKER
done
if [[ $# == 1 ]]; then
    python3 -B "$tools/pipeline_waves.py" window "$out/xsim" "$name" "$WAVE_MARKER"
    echo "Waveform: xsim -gui $out/xsim/view.wdb -view $out/xsim/waves.wcfg"
fi
