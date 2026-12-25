"""Reproducible, finite RV32IM programs. The oracle only sees linked bytes."""
import json
import os
import random
import subprocess
from pathlib import Path

from rv32i_regression import programs, REG_OPS, IMM_OPS, LOADS, STORES, BRANCHES

M_OPS = "mul mulh mulhsu mulhu div divu rem remu".split()
HERE = Path(__file__).resolve().parent
PREFIX = os.getenv("RISCV_PREFIX", "riscv64-unknown-elf-")
BASE = 0x10000


def directed():
    for name, lines in programs():
        # Step 08 rejects the eight valid M encodings only in RV32I mode.
        if name not in {f"illegal_{0x02000033 | f << 12:08x}" for f in range(8)}:
            yield name, lines
    yield "alternating", ["li x1,0xaaaaaaaa", "li x2,0x55555555",
                          "xor x3,x1,x2", "and x4,x1,x2", "ebreak"]
    yield "call_checksum", [
        "lui x31,0x10", "addi x1,x0,5", "addi x2,x0,0", "jal x5,compute",
        "sw x2,0(x31)", "ebreak", "compute: mul x3,x1,x1", "add x2,x2,x3",
        "addi x1,x1,-1", "bne x1,x0,compute", "jalr x0,0(x5)"]
    lines = []
    for a, b in [(-1,-1), (-13,3), (13,-3), (-13,-3), (13,3), (13,0),
                 (-13,0), (0,0), (-2147483648,-1), (-2147483648,1),
                 (1,-2147483648), (0x7fffffff,1), (-1,2)]:
        lines.extend([f"li x1,{a}", f"li x2,{b}"])
        lines.extend(f"{op} x{i},x1,x2" for i,op in enumerate(M_OPS,3))
        lines.extend(["mul x11,x3,x2", "div x11,x11,x2", "remu x0,x11,x1"])
    yield "m_corners", lines + ["ebreak"]
    yield "load_to_m", ["lui x31,0x10", "lw x1,0(x31)", "addi x2,x0,3",
                        "mul x1,x1,x2", "divu x2,x1,x2", "sw x2,4(x31)",
                        "lw x3,4(x31)", "add x4,x3,x2", "ebreak"]
    yield "jalr_mask", ["addi x1,x0,13", "jalr x1,0(x1)", "ecall", "ebreak"]
    yield "jalr_bad", ["jalr x1,2(x0)"]
    yield "upper_edges", ["lui x1,0x7ffff", "auipc x2,0x80000", "ebreak"]
    yield "last_fetch", ["jal x0,.+32764", ".org 32764", "addi x1,x0,1"]
    for op in ["lh","sh","lw","sw"]:
        for pos in [1,2,3]:
            if op[1] == "h" and pos == 2:
                continue
            yield f"misalign_{op}_{pos}", ["lui x1,0x10", f"{op} x1,{pos}(x1)"]
    for addr in [0x8000, 0x10000000, 0xffff0000, 0xfffffffc, 0x20000, 0x18000]:
        for op in ["lw","sw"]:
            yield f"range_{op}_{addr:08x}", [f"li x1,{addr}", f"{op} x1,0(x1)"]
    yield "end_addresses", ["lui x1,0x10", "lui x2,0x18", "lb x3,0(x1)",
                             "lh x4,-2(x2)", "lw x5,-4(x2)", "ebreak"]
    # Execute the minimum B displacement without taking an infinite loop.
    yield "b_min_untaken", ["jal x0,.+4096", ".org 4096", "bne x0,x0,.-4096", "ebreak"]
    yield "jalr_out", ["lui x1,0x10", "jalr x1,1(x1)"]
    for word in (0x04000033, 0x02001067, 0x0000100f, 0x00200073):
        yield f"reserved_{word:08x}", [f".word 0x{word:08x}"]


def random_program(seed):
    rng = random.Random(seed)
    # x31 is the data pointer. x30 is a temporary for forward indirect jumps.
    regs = range(30)
    lines = ["lui x31,0x10"] + [f"li x{i},0x{rng.getrandbits(32):08x}" for i in range(1,31)]
    choices = REG_OPS + IMM_OPS + LOADS + STORES + BRANCHES + M_OPS + [
        "jal", "jalr", "lui", "auipc", "fence"]
    for _ in range(1000):
        op = rng.choice(choices)
        d, a, b = rng.choices(regs, k=3)
        if op in REG_OPS + M_OPS:
            lines.append(f"{op} x{d},x{a},x{b}")
        elif op in IMM_OPS:
            imm = rng.randrange(32) if op in ("slli","srli","srai") else rng.randrange(-2048,2048)
            lines.append(f"{op} x{d},x{a},{imm}")
        elif op in LOADS + STORES:
            width = {"b":1, "h":2, "w":4}[op[1]]
            lines.append(f"{op} x{d},{rng.randrange(0,256,width)}(x31)")
        elif op in BRANCHES:
            lines += [f"{op} x{a},x{b},.+8", f"addi x{d},x{a},1"]
        elif op == "jal":
            lines += [f"jal x{d},.+8", "ecall"]
        elif op == "jalr":
            lines += ["auipc x30,0", f"jalr x{d},13(x30)", "ecall"]
        elif op == "fence":
            lines.append("fence")
        else:
            lines.append(f"{op} x{d},{rng.randrange(1<<20)}")
    return lines + ["ebreak"]


def build(name, lines, suite):
    if suite:
        env = HERE / "rv32im_env"
        subprocess.run([PREFIX+"gcc", "-march=rv32im", "-mabi=ilp32", "-E", "-P",
                        "-I", env, "-I", suite/"isa/macros/scalar", lines, "-o", name+".s"], check=True)
    else:
        Path(name+".s").write_text(".option norvc\n.option norelax\n.text\n.global _start\n_start:\n" +
                                   "\n".join(lines)+"\n")
    subprocess.run([PREFIX+"as", "-march=rv32im", "-mabi=ilp32", name+".s", "-o", name+".o"], check=True)
    subprocess.run([PREFIX+"ld", "-m", "elf32lriscv", "--no-relax", "-e", "_start",
                    "-Ttext=0", "-Tdata=0x10000", name+".o", "-o", name+".elf"], check=True)
    images = []
    for section in ("text","data"):
        path = Path(name+"."+section)
        subprocess.run([PREFIX+"objcopy", "-O", "binary", "-j", "."+section,
                        name+".elf", path], check=True)
        buf = path.read_bytes()
        if len(buf) > 32768 or (section == "text" and (not buf or len(buf)%4)):
            raise ValueError(f"Invalid {name} {section} size {len(buf)}")
        images.append(buf)
    return images


def prepare(first, seeds, suite):
    cases = list(directed())
    if suite:
        suite = Path(suite).resolve()
        revision = subprocess.check_output(["git","-C",suite,"rev-parse","HEAD"], text=True).strip()
        Path("suite.txt").write_text(str(suite)+"\n"+revision+"\n")
        for family in ("rv32ui","rv32um"):
            files = sorted((suite/"isa"/family).glob("*.S"))
            if not files:
                raise ValueError(f"No {family} sources in {suite}")
            for src in files:
                if src.stem not in ("fence_i","ma_data"):
                    cases.append((family+"_"+src.stem,src))
    cases.extend((f"seed_{seed}",random_program(seed)) for seed in range(first,first+seeds))
    names = [name for name,_ in cases]
    if len(set(names)) != len(names):
        raise ValueError("Duplicate program name")
    Path("cases.json").write_text(json.dumps(names,indent=2))
    with open("images.txt","w") as out:
        print(len(cases),file=out)
        for name, lines in cases:
            code, data = build(name, lines, suite if isinstance(lines,Path) else None)
            data = bytearray(data.ljust(32768,b"\0"))
            if name.startswith("seed_"):
                data[:256] = random.Random(int(name[5:]) ^ 0x1234abcd).randbytes(256)
            elif not isinstance(lines,Path):
                data[:4] = bytes.fromhex("017fff80")
                data[-4:] = bytes.fromhex("78563412")
            print(len(code)//4,file=out)
            for buf, ext in [(code,"imem"),(data,"dmem")]:
                words = [buf[i:i+4][::-1].hex() for i in range(0,len(buf),4)]
                Path(name+"."+ext+".hex").write_text("\n".join(words)+"\n")
                if ext=="imem":
                    print(*words,sep="\n",file=out)
                else:
                    entries = [(i,w) for i,w in enumerate(words) if w!="00000000"]
                    print(len(entries),file=out)
                    for i,w in entries:
                        print(i,w,file=out)
    print(f"Prepared {len(cases)} images, {seeds} random seeds")
