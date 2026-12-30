#!/usr/bin/env bash
# Run both EEMBC seed sets on the actual RTL, never on an instruction emulator.
set -euo pipefail
cd "$(dirname "$0")/../.."
root=$PWD
scripts=$root/scripts/benchmarks
core=${CORE:-all}
mode=${MODE:-full}
case "$mode" in full|debug) ;; *) echo 'Expected MODE=debug or full' >&2; exit 2;; esac
if [[ -n ${DIV_STEPS:-} && "$core" != pipeline5 ]]; then
    echo "Specify CORE=pipeline5 when selecting DIV_STEPS" >&2
    exit 2
fi
case "$core" in
    all) configs=(single_cycle multi_cycle pipeline5-2 pipeline5-1 pipeline5-4) ;;
    single_cycle|multi_cycle) configs=("$core") ;;
    pipeline5) configs=(pipeline5-"${DIV_STEPS:-2}") ;;
    *) echo "Unknown core: $core" >&2; exit 2 ;;
esac
case "${DIV_STEPS:-2}" in 1|2|4) ;; *) echo 'Expected DIV_STEPS=1, 2 or 4' >&2; exit 2;; esac
if ! command -v verilator >/dev/null && [[ -x build/coremark/tools/verilator/bin/verilator ]]; then
    export VERILATOR_ROOT="$root/build/coremark/tools/verilator"
    export PATH="$VERILATOR_ROOT/bin:$PATH"
fi
if ! command -v verilator >/dev/null; then
    echo "Install Verilator 5 (see reports/coremark/README.md)" >&2
    exit 2
fi
if [[ -z ${COREMARK_DIR:-} ]]; then
    python3 "$scripts/fetch_coremark.py"
else
    COREMARK_DIR=$(realpath -e "$COREMARK_DIR")
    export COREMARK_DIR
fi
mkdir -p build/coremark
out=$(mktemp -d "$root/build/coremark/$mode.XXXXXXXX")
echo "Output: $out"
exec > >(tee "$out/console.txt") 2>&1
{
    git rev-parse HEAD
    echo "mode=$mode configs=${configs[*]}"
    "${CROSS_COMPILE:-riscv64-unknown-elf-}gcc" --version
    verilator -V
    if [[ -n ${VERILATOR_ROOT:-} ]]; then
        grep -h '^Version:' "$VERILATOR_ROOT"/../verilator-*.dist-info/METADATA 2>/dev/null || true
    fi
    g++ --version
} > "$out/config.txt"
{
    for c in "${configs[@]}"; do
        base=${c%-*}
        cat "configs/$base/rtl.f"
        echo "configs/$base/rtl.f"
        echo "configs/$base/core.sh"
    done
    printf '%s\n' Makefile scripts/benchmarks/*.* software/benchmarks/coremark/*.* verification/benchmarks/coremark/*.*
} | sort -u | xargs sha256sum > "$out/inputs.sha256"
if [[ "$mode" == debug ]]; then echo "Debug Run (no score)"; fi
export COREMARK_DIR=${COREMARK_DIR:-$root/build/coremark/upstream}
bash "$scripts/build_image.sh" "$out"
run_config() (
    cfg=$1
    base=${cfg%-*}
    source "configs/$base/core.sh"
    hz=$(python3 -c 'import sys; print(int(float(sys.argv[1])*1e6))' "$mhz")
    steps=2
    count=320
    if [[ "$base" == pipeline5 ]]; then
        steps=${cfg#*-}
        count=880
    fi
    if [[ "$mode" == debug ]]; then count=3; fi
    count=${ITERATIONS:-$count}
    [[ "$count" =~ ^[1-9][0-9]{0,5}$ ]] || exit 2
    dir=$out/$cfg
    mkdir "$dir"
    bash "$scripts/build_model.sh" "$base" "$steps" "$dir/model" > "$dir/build.log" 2>&1 ||
        { tail -25 "$dir/build.log"; exit 1; }
    cd "$out"
    run_seed() {
        echo "Running $mode $cfg hz=$hz iterations=$count seed=$1"
        "$dir/model/Vcoremark_tb" "$hz" "$count" "$1" 4000000000 > "$dir/$2.txt"
    }
    run_seed 0 performance &
    perf=$!
    run_seed 13333 validation &
    valid=$!
    rc=0
    wait "$perf" || rc=1
    wait "$valid" || rc=1
    (( rc == 0 )) || exit 1
    python3 "$scripts/check_coremark.py" "$dir" "$mode" "$hz" "$count"
)
pids=()
for cfg in "${configs[@]}"; do
    run_config "$cfg" &
    pids+=("$!")
done
rc=0
for pid in "${pids[@]}"; do wait "$pid" || rc=1; done
(( rc == 0 )) || exit 1
bash "$scripts/division.sh" "$out" "${configs[@]}"
python3 "$scripts/summary.py" "$out" "${configs[@]}"
sha256sum --quiet -c "$out/inputs.sha256"
(cd "$out" && sha256sum coremark.elf *.hex division/*.hex */*.txt */result.json summary.tsv > artifacts.sha256)
