"""Build directed GNU RV32I images and check pre-edge System events."""
import re
import subprocess
import sys
from pathlib import Path

MASK = 0xffffffff
BASE = 0x10000
REG_OPS = "add sub sll slt sltu xor srl sra or and".split()
IMM_OPS = "addi slti sltiu xori ori andi slli srli srai".split()
BRANCHES = "beq bne blt bge bltu bgeu".split()
LOADS = "lb lh lw lbu lhu".split()
STORES = "sb sh sw".split()
NORMAL = set(REG_OPS + IMM_OPS + BRANCHES + LOADS + STORES + ["jal", "jalr", "lui", "auipc", "fence"])


def programs():
    alu = ["addi x0,x0,1", "addi x1,x0,1", "addi x2,x0,-1", "lui x3,0x80000",
           "addi x4,x3,-1", "lui x5,0xaaaaa", "addi x5,x5,-1366",
           "xori x6,x5,-1", "addi x7,x0,31", "addi x8,x0,32", "auipc x9,0xfffff"]
    alu += [f"addi x{i},x0,{i}" for i in range(10, 32)]
    for op in REG_OPS:
        for a, b in [(3, 1), (4, 1), (2, 1), (5, 6), (3, 0), (3, 7), (3, 8)]:
            alu.append(f"{op} x10,x{a},x{b}")
    for op in IMM_OPS:
        for imm in ([0, 31] if op in ("slli", "srli", "srai") else [-2048, 2047]):
            alu.append(f"{op} x11,x3,{imm}")
    yield "alu", alu + ["add x1,x1,x1", "sub x2,x1,x2", "fence", "ecall"]

    for op in BRANCHES:
        # Exactly one of the comparisons with swapped operands is true.
        pairs = [(0, 0), (1, 0)] if op in ("beq", "bne") else [(0, 1), (1, 0)]
        yield op, ["addi x1,x0,-1"] + [
            f"{op} x{pairs[0][0]},x{pairs[0][1]},.+8", "addi x2,x0,1",
            f"{op} x{pairs[1][0]},x{pairs[1][1]},.+8", "addi x3,x0,2", "ebreak"]
    yield "call", ["addi x2,x0,4", "jal x1,.+12", "jal x0,.+16", "ecall",
                   "addi x2,x2,-1", "bne x2,x0,.-4", "jalr x1,1(x1)", "ebreak"]
    yield "untaken", ["bne x0,x0,.+2", "ebreak"]
    base = ["lui x1,0x10", "lui x2,0x18"]
    lanes = []
    for i in range(4):
        lanes += [f"lb x3,{i}(x1)", f"lbu x4,{i}(x1)", f"sb x3,{3-i}(x1)"]
    for i in (0, 2):
        lanes += [f"lh x5,{i}(x1)", f"lhu x6,{i}(x1)", f"sh x6,{i}(x1)"]
    yield "lanes", base + lanes + ["lw x0,0(x1)", "lw x7,0(x1)", "sw x7,-4(x2)",
                                    "sh x7,-2(x2)", "sb x7,-1(x2)", "lbu x8,-1(x2)",
                                    "lhu x9,-2(x2)", "lw x10,-4(x2)", "ebreak"]
    yield "checksum", base + ["addi x3,x0,10", "sw x0,0(x1)", "lw x4,0(x1)",
                              "add x4,x4,x3", "sw x4,0(x1)", "addi x3,x3,-1",
                              "bne x3,x0,.-16", "ebreak"]
    yield "offsets", base + ["addi x3,x1,2047", "addi x3,x3,1", "sb x0,-2048(x3)", "ebreak"]
    yield "positive_offset", base + ["addi x3,x1,-2047", "sb x1,2047(x3)", "ebreak"]
    for op in ("lw", "sw"):
        for reg, offset in [(1, 1), (1, -4), (2, 0), (0, 0), (0, -1)]:
            yield f"{op}_{reg}_{offset}", base + [f"{op} x1,{offset}(x{reg})"]
    for i, insn in enumerate(["beq x0,x0,.+2", "jal x1,.+2", "jalr x1,3(x0)",
                              "jal x1,.+32768", "jal x0,.-4", "beq x0,x0,.-4096",
                              "beq x0,x0,.+4094", "jal x1,.-1048576", "jal x1,.+1048574"]):
        yield f"target_{i}", [insn]
    for word in [0xffffffff, 0x0000100f, 0x00001067, 0x02001013, 0x40007033,
                 0x00002063, 0x00003003, 0x00003023, 0x30001073,
                 *(0x02000033 | (f << 12) for f in range(8))]:
        yield f"illegal_{word:08x}", [f".word 0x{word:08x}"]


def prepare():
    cases = list(programs())
    with open("images.txt", "w") as images:
        print(len(cases), file=images)
        for name, lines in cases:
            Path(name + ".S").write_text(".option norvc\n.text\n" + "\n".join(lines) + "\n")
            subprocess.run(["riscv64-unknown-elf-as", "-march=rv32i", "-mabi=ilp32",
                            "-o", name + ".o", name + ".S"], check=True)
            subprocess.run(["riscv64-unknown-elf-objcopy", "-O", "binary", "-j", ".text",
                            name + ".o", name + ".bin"], check=True)
            blob = Path(name + ".bin").read_bytes()
            if len(blob) != len(lines) * 4:
                raise ValueError(f"Unexpected expansion in {name}")
            print(len(lines), file=images)
            for i in range(0, len(blob), 4):
                print(blob[i:i+4][::-1].hex(), file=images)


def signed(n, bits=32):
    sign = 1 << (bits-1)
    return (n ^ sign) - sign


def events(name, lines, coverage):
    # Interpret source operands independently of the RTL decode and ALU.
    blob = Path(name + ".bin").read_bytes()
    regs = {0: 0}
    mem = {BASE: 0x80ff7f01, BASE + 32764: 0x12345678}
    pc = 0
    for order in range(500):
        nxt = pc + 4
        addr = rd = result = rm = wm = raw = data = 0
        cause = 0
        cycles = 5
        valid = int(pc < 32768)
        word = int.from_bytes(blob[pc:pc+4], "little")
        if not valid:
            cause, addr, cycles = 2, pc, 1
        else:
            line = lines[pc//4]
            op = line.split()[0]
            args = [int(v) for v in re.findall(r"-?\d+", line[len(op):])]
            if op in ("ecall", "ebreak", ".word"):
                cause, cycles = {"ecall": 8, "ebreak": 9, ".word": 1}[op], 3
            elif op in ("lui", "auipc"):
                rd = args[0]
                result = (int(line.split(",")[1], 0) << 12) + (pc if op == "auipc" else 0)
            elif op in REG_OPS + IMM_OPS:
                rd, rs, operand = args
                a = regs[rs]
                b = regs[operand] if op in REG_OPS else operand & MASK
                shift = b & 31
                result = {"add": a+b, "sub": a-b, "sll": a << shift,
                          "slt": int(signed(a) < signed(b)), "sltu": int(a < b),
                          "xor": a ^ b, "srl": a >> shift, "sra": signed(a) >> shift,
                          "or": a | b, "and": a & b}[op.replace("i", "")]
            elif op in BRANCHES:
                a, b, offset = args
                x, y = regs[a], regs[b]
                taken = [x == y, x != y, signed(x) < signed(y), signed(x) >= signed(y),
                         x < y, x >= y][BRANCHES.index(op)]
                coverage.add((op, taken))
                if taken:
                    nxt = pc + offset
            elif op in ("jal", "jalr"):
                rd = args[0]
                result = pc + 4
                nxt = pc + args[1] if op == "jal" else (regs[args[2]] + args[1]) & ~1
            elif op in LOADS + STORES:
                reg, offset, base = args
                addr = (regs[base] + offset) & MASK
                width = {"b": 1, "h": 2, "w": 4}[op[1]]
                lane = addr % 4
                key = addr - lane
                mask = ((1 << width)-1) << lane
                if addr % width or not BASE <= addr < BASE + 32768:
                    cause = (5 if addr % width else 4) + 2 * (op in STORES)
                    cycles = 4
                elif op in LOADS:
                    cycles, rd, rm = 7, reg, mask
                    raw = mem[key]
                    value = (raw >> (8*lane)) & ((1 << (8*width))-1)
                    result = value if op.endswith("u") else signed(value, 8*width)
                else:
                    wm = mask
                    bits = ((1 << (width*8))-1) << (8*lane)
                    data = (regs[reg] << (8*lane)) & bits
                    mem[key] = (mem[key] & ~bits) | data
            elif op == "fence":
                cycles = 3
            else:
                raise ValueError(line)
            nxt &= MASK
            if nxt % 4:
                cause, addr = 3, nxt
                cycles = 5 if op in BRANCHES else 4
        if cause:
            if name == "checksum" and mem[BASE] != sum(range(1, 11)):
                raise ValueError("Reference checksum")
            yield [cycles, "halt", cause, pc, word, addr, valid, mem[BASE], mem[BASE+32764]]
            return
        coverage.add(op)
        regs[rd] = result & MASK if rd else 0
        yield [cycles, order, pc, word, nxt, int(rd != 0), rd, regs[rd],
               addr if rm or wm else None, rm, wm, raw if rm else None, data if wm else None]
        pc = nxt
    raise ValueError("Reference timeout " + name)


def check():
    coverage = set()
    count = cycles = 0
    with open("trace.txt") as trace:
        for index, (name, lines) in enumerate(programs()):
            for expected in events(name, lines, coverage):
                fields = trace.readline().split()
                try:
                    if len(fields) != len(expected)+1 or int(fields[0]) != index:
                        raise ValueError("event length or case")
                    for k, value in enumerate(expected, 1):
                        if value is None or fields[k] == value:
                            continue
                        actual = int(fields[k], 10 if k == 1 else 16)
                        if k == 13:
                            actual &= sum(255 << (8*i) for i in range(4) if expected[10] & (1 << i))
                        if actual != value:
                            raise ValueError(f"field {k}")
                except ValueError as error:
                    raise SystemExit(f"{name} {error} expected {expected} actual {fields}") from error
                if expected[1] != "halt":
                    count += 1
                    cycles += expected[0]
            print(f"checked {name}")
        if trace.read().strip():
            raise SystemExit("Surplus events")
    required = NORMAL | {(op, taken) for op in BRANCHES for taken in (False, True)}
    if required - coverage:
        raise SystemExit(f"Missing {required - coverage}")
    print(f"PASS: {index+1} cases, {count} commits, {cycles} cycles, {len(NORMAL)} mnemonics, 12 branch outcomes")


if __name__ == "__main__":
    {"prepare": prepare, "check": check}[sys.argv[1]]()
