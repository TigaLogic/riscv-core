#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/multi_cycle}"
case "${1:-rv32i}" in
    rv32i) program=step07_smoke; isa=rv32i ;;
    rv32im) program=step11_mdu; isa=rv32im ;;
    *) echo "Expected rv32i or rv32im" >&2; exit 2 ;;
esac
mkdir -p "$build_dir/$program"
run_dir="$(mktemp -d "$build_dir/$program/run.XXXXXXXX")"
cd "$run_dir"
riscv64-unknown-elf-as -march="$isa" -mabi=ilp32 -o smoke.o "$repo_dir/software/tests/multi_cycle/$program.S"
riscv64-unknown-elf-ld -m elf32lriscv --no-relax -Ttext=0 -Tdata=0x10000 -e _start -o smoke.elf smoke.o
riscv64-unknown-elf-objdump -d -M no-aliases smoke.elf > smoke.dis
for section in text data; do
    riscv64-unknown-elf-objcopy -O binary -j ".$section" smoke.elf "$section.bin"
done
python3 - <<'PY'
from pathlib import Path
for section, name in [('text','imem'), ('data','dmem')]:
    raw = Path(section+'.bin').read_bytes()
    if len(raw) != 32768:
        raise SystemExit(f"Unexpected {section} size: {len(raw)}")
    words = [raw[i:i+4][::-1].hex() for i in range(0,len(raw),4)]
    Path('smoke_'+name+'.hex').write_text('\n'.join(words)+'\n')
PY
echo "$run_dir"
