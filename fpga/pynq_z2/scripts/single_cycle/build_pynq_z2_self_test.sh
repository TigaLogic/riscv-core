#!/usr/bin/env bash
set -euo pipefail
repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
build_dir="${RISCV_BUILD_DIR:-$repo_dir/build/pynq_z2/single_cycle}"
program_dir="$repo_dir/software/tests/single_cycle"
mkdir -p "$build_dir/pynq_z2/program"
run_dir="$(mktemp -d "$build_dir/pynq_z2/program/run.XXXXXXXX")"
riscv64-unknown-elf-as -march=rv32im -mabi=ilp32 -o "$run_dir/program.o" "$program_dir/pynq_z2_self_test.S"
riscv64-unknown-elf-ld -m elf32lriscv -Ttext=0 --no-relax -e _start -o "$run_dir/program.elf" "$run_dir/program.o"
riscv64-unknown-elf-objcopy -O binary -j .text "$run_dir/program.elf" "$run_dir/program.bin"
riscv64-unknown-elf-objdump -d -M no-aliases "$run_dir/program.elf" > "$run_dir/disassembly.txt"
python3 - "$run_dir/program.bin" "$program_dir/pynq_z2_self_test.hex" <<'PY'
import sys
from pathlib import Path
data = Path(sys.argv[1]).read_bytes()
assert len(data) % 4 == 0 and len(data) <= 1024, len(data)
print(f"Self-test ROM: {len(data)//4} instructions / 256 words")
data = data.ljust(1024, b'\0')
Path(sys.argv[2]).write_text("".join(
    f"{int.from_bytes(data[i:i+4], 'little'):08x}\n" for i in range(0, len(data), 4)
))
PY

python3 "$program_dir/pynq_z2_self_test_reference.py"
