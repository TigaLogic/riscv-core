#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
port="$PWD/software/benchmarks/coremark"
src=$(realpath -e "${COREMARK_DIR:-build/coremark/upstream}")
out=$(realpath -e "$1")
(cd "$src" && sha256sum -c "$port/upstream.sha256" && md5sum -c coremark.md5)
cd "$out"
prefix=${CROSS_COMPILE:-riscv64-unknown-elf-}
flags=(-march=rv32im -mabi=ilp32 -O2 -ffreestanding -fno-builtin -fno-common
       -msmall-data-limit=0 -mstrict-align -nostdlib -static -Wl,--no-relax,--build-id=none)
"${prefix}gcc" "${flags[@]}" "-DFLAGS_STR=\"${flags[*]}\"" -I"$src" -I"$port" \
    -T "$port/link.ld" -Wl,-Map=coremark.map "$port/start.S" "$port/core_portme.c" \
    "$src"/core_{main,list_join,matrix,state,util}.c -lgcc -o coremark.elf
"${prefix}size" coremark.elf
"${prefix}objdump" -d coremark.elf > disassembly.txt
"${prefix}objcopy" -O binary -j .text coremark.elf imem.bin
"${prefix}objcopy" -O binary -j .data coremark.elf dmem.bin
python3 - <<'PY'
import struct
from pathlib import Path
for name in ('imem', 'dmem'):
    data = Path(name+'.bin').read_bytes()
    if not 0 < len(data) <= (32768 if name == 'imem' else 32512):
        raise SystemExit('Invalid size: '+name)
    words = struct.iter_unpack('<I', data.ljust(32768, b'\0'))
    Path(name+'.hex').write_text(''.join('%08x\n' % w for w in words))
PY
sha256sum coremark.elf imem.hex dmem.hex
