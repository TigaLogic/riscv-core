#!/usr/bin/env bash
set -euo pipefail

arch_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
program_dir="$arch_dir/verification/programs"
mkdir -p "$arch_dir/build/rv32im_core/program"
run_dir="$(mktemp -d "$arch_dir/build/rv32im_core/program/run.XXXXXXXX")"
riscv64-unknown-elf-as -march=rv32im -mabi=ilp32 -o "$run_dir/program.o" "$program_dir/rv32im_core_test.S"
riscv64-unknown-elf-ld -m elf32lriscv -Ttext=0 --no-relax -e _start -o "$run_dir/program.elf" "$run_dir/program.o"
riscv64-unknown-elf-objcopy -O binary -j .text "$run_dir/program.elf" "$run_dir/program.bin"
python3 - "$run_dir/program.bin" "$program_dir/rv32im_core_test.hex" <<'PY'
import sys
from pathlib import Path
binary = Path(sys.argv[1]).read_bytes()
assert len(binary) == 1024
Path(sys.argv[2]).write_text("".join(
    f"{int.from_bytes(binary[i:i+4], 'little'):08x}\n" for i in range(0, len(binary), 4)
))
PY
python3 "$program_dir/rv32im_core_reference.py"
