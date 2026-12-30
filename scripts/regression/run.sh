#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/../.."
case "$CORE" in
    single_cycle|multi_cycle|pipeline5) source "configs/$CORE/core.sh" ;;
    *) echo "NOT IMPLEMENTED: $CORE" >&2; exit 2 ;;
esac
target=$1
case "$target" in
    impl) base=build/pynq_z2 ;;
    coremark) exec bash scripts/benchmarks/run_coremark.sh ;;
    sim|regression|synth) base=build ;;
    *) exit 2 ;;
esac

sim_scripts="scripts/simulation/$CORE"
board_scripts="fpga/pynq_z2/scripts/$CORE"
mkdir -p "$base/$CORE"
out=$(mktemp -d "$PWD/$base/$CORE/$target.XXXXXXXX")
echo "Output: $out"
export RISCV_BUILD_DIR="$out"
export XILINX_LOCAL_USER_DATA="$out/vivado_user"
mkdir "$XILINX_LOCAL_USER_DATA"
exec > >(tee "$out/console.txt") 2>&1

# Use repository-relative inputs and per-run outputs. Keep the manifests
# outside the set of files being hashed.
{
    git rev-parse HEAD
    echo "core=$CORE target=$target suite=$SUITE sim=$SIM"
    if [[ "$CORE" == pipeline5 ]]; then echo "simulation_pair=iverilog,xsim"; fi
    echo "system=$top board=$board part=xc7z020clg400-1 cpu_mhz=$mhz"
    cat "configs/$CORE/core.sh"
    if [[ "$target" == synth || "$target" == impl || "$SIM" == xsim || "$CORE" == pipeline5 ]]; then
        vivado -version
    fi
    if [[ "$target" == regression || "$target" == sim && ( "$SIM" == iverilog || "$CORE" == pipeline5 ) ]]; then
        iverilog -V 2>&1 | sed -n '1p'
    fi
} > "$out/config.txt"

declare -A seen
while IFS= read -r path; do
    if [[ ! -s "$path" || -v seen[$path] ]]; then
        echo "Missing or duplicate RTL source: $path" >&2
        exit 1
    fi
    seen[$path]=1
done < "configs/$CORE/rtl.f"
test -v "seen[rtl/cores/rv32/$CORE/top/$top.sv]"
test -s "fpga/pynq_z2/rtl/$CORE/$board.sv"
test -s "fpga/pynq_z2/constraints/${constraint_core:-$CORE}/pynq_z2.xdc"
find Makefile rtl verification software configs scripts fpga -type f ! -path '*/__pycache__/*' -print0 |
    sort -z | xargs -0 sha256sum > "$out/inputs.sha256"

record_artifacts() {
    cd "$out"
    find . -type f \( -name '*.bit' -o -name '*.rpt' -o -name '*.dcp' -o -name '*.hex' \) -print0 |
        sort -z | xargs -0 -r sha256sum > artifacts.sha256
}
trap record_artifacts EXIT

case "$target" in
    synth) bash "${synthesis[@]}" ;;
    impl) bash "$board_scripts/run_pynq_z2_impl.sh" "$mhz" ;;
    sim|regression)
        case "$SIM" in
            iverilog) suffix=tb ;;
            xsim) suffix=xsim ;;
            *) echo "Expected iverilog or xsim" >&2; exit 2 ;;
        esac
        if [[ "$CORE" == pipeline5 ]]; then
            # Lab 03 scripts compare Icarus and XSim outputs in the same run.
            regression="scripts/regression/$CORE"
            if [[ "$target" == sim ]]; then
                bash "$regression/run_rv32im_mdu.sh"
                exit 0
            fi
            for unit in "${units[@]}"; do
                bash "$sim_scripts/run_${unit}.sh"
            done
            bash "$regression/run_rv32i_regression.sh"
            bash "$regression/run_rv32im_mdu.sh"
            args=()
            if [[ -n "$SUITE" ]]; then args=(--suite "$SUITE"); fi
            bash "$regression/run_rv32im_hazards.sh" "${args[@]}"
            bash "$regression/run_rv32im_random.sh"
            bash "$regression/run_rv32im_waves.sh"
            bash "$board_scripts/run_pynq_z2_tb.sh" iverilog
            exit 0
        fi
        if [[ "$target" == sim ]]; then
            if [[ "$CORE" == single_cycle ]]; then
                bash "$sim_scripts/run_rv32im_$suffix.sh"
            else
                bash "$sim_scripts/run_unit_tb.sh" rv32im_integration "$SIM"
            fi
            exit 0
        fi
        if [[ "$CORE" == single_cycle ]]; then
            for unit in "${units[@]}"; do
                bash "$sim_scripts/run_${unit}_$suffix.sh"
            done
        else
            bash "$sim_scripts/run_reused_units.sh" "$SIM"
            for unit in "${units[@]}"; do
                bash "$sim_scripts/run_unit_tb.sh" "$unit" "$SIM"
            done
            bash "scripts/regression/$CORE/run_rv32i_regression.sh" "$SIM"
            args=()
            if [[ -n "$SUITE" ]]; then args=(--suite "$SUITE"); fi
            bash "scripts/regression/$CORE/run_rv32im_regression.sh" "$SIM" "${args[@]}"
        fi
        bash "$board_scripts/run_pynq_z2_tb.sh" iverilog
        ;;
esac
