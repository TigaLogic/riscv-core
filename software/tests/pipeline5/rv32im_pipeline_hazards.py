"""Mixed RV32IM dependences for the pipeline, checked by the Lab 02 interpreter.

prepare [SUITE]   build images.txt from the programs below, the Lab 02 directed
                  programs and, with a riscv-tests checkout, its compatible tests
check             compare trace.txt and bus.txt, then measure dependence coverage

Coverage is recomputed from the retired instructions, not from the generator.
"""
import json
import math
import random
import sys
from itertools import chain, product
from pathlib import Path

from rv32im_pipeline_mdu import compare
import rv32im_cases as lab02
from rv32im import BR, DIV, LOAD, MULT, STORE, decode

MASK = 0xffffffff
PRODUCERS = "alu load mul div div0 link".split()
FILLERS = "alu load store mul div taken".split()
SLOTS = ("alu.rs1 alu.rs2 mul.rs1 mul.rs2 div.rs1 div.rs2 load.addr store.addr store.data "
         "branch.rs1 branch.rs2 jalr.rs1").split()
ADDRESS = {"load.addr", "store.addr"}
DATA_REGION, SLOT_A, SLOT_B = 0x10080, 64, 68
# Constants kept for the whole program. x31 is the data base.
CONSTANTS = {12: 0x9e3779b9, 13: 7, 15: 0x20000001, 17: 1 << 28, 31: 0x10000}
POISON = 0x5a5a5a5a


def li(reg, value):
    """Always two instructions, so every line is one word."""
    value &= MASK
    low = (value & 0xfff ^ 0x800) - 0x800
    return [f"lui x{reg},0x{(value - low & MASK) >> 12:x}", f"addi x{reg},x{reg},{low}"]


def producer(kind, rd, value, src, slot, variant):
    """Setup lines and the instructions that give rd its value. 0 <= value < 2**28."""
    if kind == "alu":
        return li(src, value - CONSTANTS[12]), [f"add x{rd},x{src},x12"]
    if kind == "load":
        return li(src, value) + [f"sw x{src},{slot}(x31)"], [f"lw x{rd},{slot}(x31)"]
    if kind == "mul":
        if variant:
            return li(src, value << 4), [f"mulhu x{rd},x{src},x17"]
        return li(src, value * pow(7, -1, 1 << 32)), [f"mul x{rd},x{src},x13"]
    if kind == "div":
        if variant:
            return li(src, value + CONSTANTS[15]), [f"remu x{rd},x{src},x15"]
        return li(src, value * 7 + 3), [f"div x{rd},x{src},x13"]
    if kind == "div0":
        return li(src, value), [f"rem{'u' * variant} x{rd},x{src},x0"]
    # The skipped word is an M instruction to the same register.
    return [], [f"jal x{rd},.+8", f"div x{rd},x12,x12"]


FILLER = {"alu": ["add x21,x12,x13"], "load": ["lw x22,100(x31)"], "store": ["sw x12,100(x31)"],
          "mul": ["mul x23,x12,x13"], "div": ["div x24,x12,x13"],
          "taken": ["beq x0,x0,.+8", "mul x5,x12,x13"]}
CONSUMER = {"alu.rs1": ["sub x6,x5,x12"], "alu.rs2": ["sub x6,x12,x5"],
            "mul.rs1": ["mulhsu x6,x5,x12"], "mul.rs2": ["mulh x6,x12,x5"],
            "div.rs1": ["divu x6,x5,x13"], "div.rs2": ["rem x6,x12,x5"],
            "load.addr": ["lw x6,0(x5)"], "store.addr": ["sw x12,0(x5)"],
            "store.data": ["sw x5,96(x31)"],
            # x14 equals the forwarded value, so a stale one flips the outcome.
            "branch.rs1": ["beq x5,x14,.+8", "div x6,x5,x5"],
            "branch.rs2": ["bne x14,x5,.+8", "addi x6,x5,1"]}


class Program(list):
    def __init__(self):
        super().__init__(chain(*(li(r, v) for r, v in CONSTANTS.items())))

    def add(self, kind, slot, fillers, value, variant):
        """One producer, its fillers and one consumer of x5."""
        for real in (False, True):
            setup, make = producer(kind, 5, value, 10, SLOT_A, variant)
            head = li(5, POISON) + setup
            if slot.startswith("branch"):
                head += li(14, value)
            link = 4*(len(self) + len(head) + 1)
            body = head + make + list(chain(*(FILLER[f] for f in fillers)))
            target = 4*(len(self) + len(body) + 2)
            if kind == "link":
                value = link
            if slot == "jalr.rs1":
                body += [f"jalr x6,{target - value if kind == 'link' else 1}(x5)", "div x6,x5,x5"]
                value = value if kind == "link" else target
            else:
                body += CONSUMER[slot]
            if real:
                self += body


def matrix(rng):
    for kind in PRODUCERS:
        program = Program()
        for slot in SLOTS:
            if kind == "link" and slot in ADDRESS:
                continue        # A text address is not a legal data address.
            shapes = [[]] + [[f]*n for n in (1, 2, 3) for f in FILLERS]
            for n, fillers in enumerate(shapes):
                value = (DATA_REGION + 4*rng.randrange(16) if slot in ADDRESS
                         else rng.randrange(1, 1 << 28))
                program.add(kind, slot, fillers, value, n & 1)
        yield f"dep_{kind}", program + ["ebreak"]


def pairs(rng):
    """Two producers in a row: one per source, then both writing the same register."""
    for older in PRODUCERS:
        program = Program()
        for n, younger in enumerate(PRODUCERS):
            uses = ["sub x6,x5,x8", "sub x6,x8,x5", "mul x6,x5,x8", "mulhu x6,x8,x5",
                    "div x6,x5,x8", "remu x6,x8,x5", "bltu x5,x8,.+8", "bge x8,x5,.+8"]
            if older != "link":
                uses.append("sw x8,0(x5)")
            if younger != "link":
                uses.append("sw x5,0(x8)")
            for i, use in enumerate(uses):
                values = [rng.randrange(1, 1 << 28) for _ in range(2)]
                if use.startswith("sw"):
                    values["x8," not in use] = DATA_REGION + 4*rng.randrange(16)
                setup_a, make_a = producer(older, 5, values[0], 10, SLOT_A, i & 1)
                setup_b, make_b = producer(younger, 8, values[1], 11, SLOT_B, i >> 1 & 1)
                program += li(5, POISON) + li(8, ~POISON) + setup_a + setup_b + make_a + make_b
                program += [use] + ["mul x6,x6,x6"]*use.startswith("b")
            for slot in ("alu.rs1", "mul.rs2", "div.rs1", "store.data", "branch.rs1"):
                values = [rng.randrange(1, 1 << 28) for _ in range(2)]
                setup_a, make_a = producer(older, 5, values[0], 10, SLOT_A, n & 1)
                setup_b, make_b = producer(younger, 5, values[1], 11, SLOT_B, n & 1)
                program += setup_a + setup_b + li(14, values[1]) + make_a + make_b + CONSUMER[slot]
        yield f"pair_{older}", program + ["ebreak"]


def zero_register():
    program = Program()
    for kind in PRODUCERS:
        for use in ("add x6,x0,x12", "mul x6,x0,x12", "divu x6,x12,x0", "sw x0,96(x31)",
                    "beq x0,x12,.+8"):
            setup, make = producer(kind, 0, 1234567, 10, SLOT_A, 0)
            program += setup + make + [use]
    yield "write_x0", program + ["ebreak"]


def self_chain(rng):
    program = Program() + li(5, 0x89abcdef)
    for n in range(256):
        sources = rng.choice(["x5,x5", "x5,x12", "x12,x5", "x5,x13", "x5,x0"])
        program.append(f"{rng.choice(lab02.M_OPS)} x5,{sources}")
        # Zero is absorbing. Leave it through a different path each time.
        program.append(rng.choice(["sw x5,96(x31)", "xor x5,x5,x12", "addi x5,x5,-3"]))
        if program[-1].startswith("sw"):
            program.append("lw x5,96(x31)")
    yield "m_self_chain", program + ["ebreak"]


# Small programs with a result computed here, not by the interpreter.
def kernels():
    cells = [i*i + 3 for i in range(32)]
    total = sum(cells[4*i+k]*cells[16+4*k+j] for i, j, k in product(range(4), repeat=3))
    yield "kernel_matmul", total, """
        lui x31,0x10
        addi x1,x0,0
        addi x2,x31,512
        addi x3,x0,32
    fill: mul x4,x1,x1
        addi x4,x4,3
        sw x4,0(x2)
        addi x2,x2,4
        addi x1,x1,1
        blt x1,x3,fill
        addi x20,x0,0
        addi x3,x0,4
        addi x5,x0,0
    row: addi x6,x0,0
    col: addi x7,x0,0
        addi x8,x0,0
    dot: mul x9,x5,x3
        add x9,x9,x7
        slli x9,x9,2
        add x9,x9,x31
        lw x10,512(x9)
        mul x11,x7,x3
        add x11,x11,x6
        slli x11,x11,2
        add x11,x11,x31
        lw x12,576(x11)
        mul x13,x10,x12
        add x8,x8,x13
        addi x7,x7,1
        blt x7,x3,dot
        add x20,x20,x8
        addi x6,x6,1
        blt x6,x3,col
        addi x5,x5,1
        blt x5,x3,row
        sw x20,0(x31)
        ebreak"""
    number = [(1071, 462), (123456789, 987654321), (0xffffffff, 65535), (17, 0), (4096, 1536)]
    lines = ["lui x31,0x10", "addi x20,x0,0"]
    for n, (a, b) in enumerate(number):
        lines += [f"li x1,{a}", f"li x2,{b}", f"beq x2,x0,done{n}", f"loop{n}: remu x3,x1,x2",
                  "mv x1,x2", "mv x2,x3", f"bne x3,x0,loop{n}", f"done{n}: add x20,x20,x1"]
    yield "kernel_gcd", sum(math.gcd(*pair) for pair in number), \
        "\n".join(lines + ["sw x20,0(x31)", "ebreak"])
    yield "kernel_decimal", 3000000019, """
        lui x31,0x10
        li x1,3000000019
        addi x2,x0,10
        addi x3,x31,256
    put: remu x4,x1,x2
        sb x4,0(x3)
        divu x1,x1,x2
        addi x3,x3,1
        bne x1,x0,put
        addi x4,x31,256
        addi x5,x0,0
    get: addi x3,x3,-1
        mul x5,x5,x2
        lbu x6,0(x3)
        add x5,x5,x6
        bne x3,x4,get
        sw x5,0(x31)
        ebreak"""
    value = 2166136261
    for byte in range(64):
        value = (value ^ (byte*37 & 255))*16777619 & MASK
    yield "kernel_hash", value, """
        lui x31,0x10
        li x1,2166136261
        li x2,16777619
        addi x3,x0,37
        addi x4,x0,0
        addi x5,x0,64
        sw x1,4(x31)
    loop: mul x6,x4,x3
        sb x6,8(x31)
        lbu x7,8(x31)
        lw x1,4(x31)
        xor x1,x1,x7
        mul x1,x1,x2
        sw x1,4(x31)
        addi x4,x4,1
        bne x4,x5,loop
        lw x8,4(x31)
        sw x8,0(x31)
        ebreak"""
    primes = sum(all(n % d for d in range(2, n)) for n in range(2, 80))
    yield "kernel_primes", primes, """
        lui x31,0x10
        addi x1,x0,2
        addi x2,x0,80
        addi x9,x0,0
    next: addi x3,x0,2
    try: mul x4,x3,x3
        bltu x1,x4,prime
        rem x5,x1,x3
        beq x5,x0,skip
        addi x3,x3,1
        jal x0,try
    prime: addi x9,x9,1
    skip: addi x1,x1,1
        bne x1,x2,next
        sw x9,0(x31)
        ebreak"""


def hazard_programs():
    rng = random.Random(317)
    yield from matrix(rng)
    yield from pairs(rng)
    yield from zero_register()
    yield from self_chain(rng)
    for name, _, text in kernels():
        yield name, text.splitlines()


def prepare(suite=None):
    directed = lab02.directed
    # young_illegal stops on an M encoding, which is legal here.
    lab02.directed = lambda: chain(hazard_programs(), (
        case for case in directed() if case[0] != "young_illegal"))
    lab02.prepare(0, 0, suite)      # Random programs belong to task 03.18.


def classify(op, divisor):
    if op in DIV:
        return "div" if divisor else "div0"
    return ("mul" if op in MULT else "load" if op in LOAD else "store" if op in STORE else
            "branch" if op in BR else "link" if op in ("jal", "jalr") else
            "fence" if op == "fence" else "alu")


def sources(op, word):
    """Consumer slot of each source register the instruction reads."""
    rs1, rs2, kind = word >> 15 & 31, word >> 20 & 31, classify(op, 1)
    if op in ("lui", "auipc", "jal", "fence"):
        return []
    if kind == "store":
        return [("store.addr", rs1), ("store.data", rs2)]
    if kind == "load":
        return [("load.addr", rs1)]
    if op == "jalr":
        return [("jalr.rs1", rs1)]
    reads = [(kind + ".rs1", rs1)]
    return reads + [(kind + ".rs2", rs2)]*(word & 127 in (0x33, 0x63))


def dependences(events, bins):
    regs = [0]*32
    history = []        # (class, rd field, taken) of retired instructions
    for order, pc, word, nxt, write, *_ in events:
        op = decode(word)
        reads = sources(op, word)
        near = {}
        for slot, reg in reads:
            for d, (kind, rd, _) in enumerate(reversed(history[-4:]), 1):
                if rd != reg:
                    continue
                between = {"taken" if t else k for k, _, t in history[len(history)-d+1:]}
                if reg == 0:
                    if d == 1:
                        bins.add(("x0", kind, slot))
                    break
                bins.add(("near", kind, slot, d))
                if len(between) == 1:
                    bins.add(("across", kind, slot, d, *between))
                if d == 1 and len(history) > 1 and history[-2][1] == reg:
                    bins.add(("shadow", history[-2][0], kind, slot))
                near[slot] = kind, d
                break
        if len(near) == 2 and {d for _, d in near.values()} == {1, 2}:
            (first, (a, da)), (_, (b, _)) = near.items()
            older, younger = (a, b) if da == 2 else (b, a)
            bins.add(("dual", older, younger, first.split(".")[0], da == 2))
        kind = classify(op, regs[word >> 20 & 31])
        rd = word >> 7 & 31 if kind not in ("store", "branch", "fence") else None
        history.append((kind, rd, kind == "branch" and nxt != pc + 4))
        if write:
            regs[write[0]] = write[1]


def required():
    slots = {p: [s for s in SLOTS if p != "link" or s not in ADDRESS] for p in PRODUCERS}
    yield "producer x consumer x distance 1-4", {
        ("near", p, s, d) for p in PRODUCERS for s in slots[p] for d in range(1, 5)}
    yield "with each class in between", {
        ("across", p, s, d, f) for p in PRODUCERS for s in slots[p]
        for d in (2, 3, 4) for f in FILLERS}
    yield "two producers, one per source", {
        ("dual", a, b, use, order) for a, b in product(PRODUCERS, repeat=2)
        for use in ("alu", "mul", "div", "branch", "store") for order in (True, False)
        if use != "store" or (a if order else b) != "link"}
    yield "same register written twice", {
        ("shadow", a, b, s) for a, b in product(PRODUCERS, repeat=2)
        for s in ("alu.rs1", "mul.rs2", "div.rs1", "store.data", "branch.rs1")}
    yield "x0 written then read", {
        ("x0", p, s) for p in PRODUCERS
        for s in ("alu.rs1", "mul.rs1", "div.rs2", "store.data", "branch.rs1")}


def check():
    names = json.loads(Path("cases.json").read_text())
    expected = {name: value for name, value, _ in kernels()}
    hazard = {name for name, _ in hazard_programs()}
    bins, ops = set(), set()

    def kind(name):
        return ("hazards" if name in hazard else
                "riscv-tests" if name.startswith(("rv32ui_", "rv32um_")) else "lab02")

    for name, events, coverage in compare(names, kind, 10000):
        halt = events[-1]
        if kind(name) != "lab02" and halt[1] != 9:
            raise SystemExit(f"{name} did not reach EBREAK: {halt}")
        if name in expected and halt[6] != expected.pop(name) & MASK:
            raise SystemExit(f"{name} result {halt[6]:08x}")
        ops |= {item for item in coverage if item in lab02.M_OPS}
        if kind(name) == "hazards":
            dependences(events[:-1], bins)
    missing = []
    for title, wanted in required():
        print(f"coverage {title}: {len(wanted & bins)}/{len(wanted)}")
        missing += sorted(wanted - bins, key=str)
    if missing or expected or ops != set(lab02.M_OPS):
        raise SystemExit(f"Missing {len(missing)} {missing[:8]} {expected} {ops}")
    print(f"PASS: RV32IM mixed dependences match reference, {len(names)} programs")


if __name__ == "__main__":
    {"prepare": prepare, "check": check}[sys.argv[1]](*sys.argv[2:])
