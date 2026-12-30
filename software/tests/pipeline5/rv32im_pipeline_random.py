"""Random RV32IM differential test, checked by the Lab 02 interpreter.

prepare [--first N] [--seeds N]   build N Lab 02 random programs (seed_N) and N
                                  hazard-heavy ones (seed_1000000+N)
check                             compare retirement, RAM accesses and final memory

The Lab 02 programs run straight ahead over 30 registers. The others use eight
registers and 64 data bytes, with loops, computed addresses, wrong paths holding
any instruction, and one of the nine stop causes at the end.
"""
import argparse
import json
import random
import sys
from collections import Counter
from pathlib import Path

from rv32im_pipeline_mdu import compare
import rv32im_pipeline_hazards as hazards
import rv32im_cases as lab02
from rv32im import NORMAL, decode

HAZARD = 1000000
CORNERS = [0, 1, 0xffffffff, 0x80000000, 0x7fffffff, 2, 0xfffffffd, 0x10000, 0xffff]
LOADS = [("lb", 1), ("lbu", 1), ("lh", 2), ("lhu", 2), ("lw", 4)]
STORES = [("sb", 1), ("sh", 2), ("sw", 4)]
# x1-x8 pool, x28 text address, x29 loop count, x30 data address, x31 data base.
POOL = range(1, 9)
STOPS = {1: "illegal", 2: "fetch range", 3: "target", 4: "load range", 5: "load align",
         6: "store range", 7: "store align", 8: "ecall", 9: "ebreak"}


class Generator:
    def __init__(self, seed):
        self.rng = random.Random(seed)
        self.lines = []
        self.recent = [1, 2]

    def reg(self):
        """Half of the sources come from the last two destinations."""
        if self.rng.random() < .5:
            return f"x{self.rng.choice(self.recent)}"
        return f"x{self.rng.choice(POOL)}"

    def dest(self):
        rd = self.rng.choice(POOL)
        self.recent = [self.recent[1], rd]
        return f"x{rd}"

    def value(self):
        rng = self.rng
        return rng.choice(CORNERS) if rng.random() < .4 else rng.getrandbits(rng.randrange(1, 33))

    def simple(self):
        """One legal instruction that falls through."""
        rng, reg = self.rng, self.reg
        kind = rng.choices(["alu", "imm", "m", "load", "store", "upper", "fence"],
                           [25, 15, 25, 16, 14, 4, 1])[0]
        # Pick the sources before the destination becomes the newest one.
        a, b = reg(), reg()
        if kind == "store":
            op, size = rng.choice(STORES)
            return f"{op} {a},{rng.randrange(0, 64, size)}(x31)"
        if kind == "fence":
            return "fence"
        rd = self.dest() if rng.random() < .95 else "x0"
        if kind == "alu":
            return f"{rng.choice(lab02.REG_OPS)} {rd},{a},{b}"
        if kind == "imm":
            op = rng.choice(lab02.IMM_OPS)
            low, high = (0, 32) if op in ("slli", "srli", "srai") else (-2048, 2048)
            return f"{op} {rd},{a},{rng.randrange(low, high)}"
        if kind == "m":
            return f"{rng.choice(lab02.M_OPS)} {rd},{a},{b if rng.random() < .9 else 'x0'}"
        if kind == "load":
            op, size = rng.choice(LOADS)
            return f"{op} {rd},{rng.randrange(0, 64, size)}(x31)"
        return f"{rng.choice(['lui', 'auipc'])} {rd},{rng.randrange(1 << 20)}"

    def junk(self):
        """Never executed, so any instruction is allowed."""
        rng = self.rng
        return rng.choice([self.simple(), self.simple(), "ecall", "ebreak", ".word 0xffffffff",
                           f"sw {self.reg()},0({self.reg()})", f"lw {self.reg()},1(x31)",
                           f"div {self.reg()},{self.reg()},{self.reg()}", "jal x1,.-4",
                           f"jalr x2,0({self.reg()})", f"sw {self.reg()},8(x31)"])

    def emit(self, *lines):
        self.lines += lines

    def straight(self):
        self.emit(*(self.simple() for _ in range(self.rng.randrange(2, 9))))

    def branch(self):
        """Either direction must be legal."""
        skip = self.rng.randrange(1, 4)
        self.emit(f"{self.rng.choice(lab02.BRANCHES)} {self.reg()},{self.reg()},.+{4*skip + 4}",
                  *(self.simple() for _ in range(skip)))

    def pointer(self):
        """An address computed from pool data, right before its use."""
        rng, source = self.rng, self.reg()
        op, size = rng.choice(LOADS + STORES)
        self.emit(rng.choice([f"mul x30,{source},{self.reg()}", f"divu x30,{source},{self.reg()}",
                              f"lw x30,{rng.randrange(0, 64, 4)}(x31)", f"xor x30,{source},x31"]),
                  f"andi x30,x30,{64 - size}", "add x30,x30,x31")
        if rng.random() < .5:
            self.emit(self.simple())
        self.emit(f"{op} {self.reg()},0(x30)")

    def jump(self):
        rng = self.rng
        skip = rng.randrange(1, 4)
        kind = rng.randrange(3)
        link = rng.choice(["x0", self.dest()])
        if kind == 0:
            self.emit(f"jal {link},.+{4*skip + 4}")
        elif kind == 1:
            self.emit("auipc x28,0", f"jalr {link},{4*skip + 8 + rng.randrange(2)}(x28)")
        else:           # The target comes from memory.
            self.emit("auipc x28,0", "sw x28,128(x31)", "lw x28,128(x31)",
                      f"jalr {link},{4*skip + 16}(x28)")
        self.emit(*(self.junk() for _ in range(skip)))

    def loop(self):
        self.emit(f"addi x29,x0,{self.rng.randrange(2, 7)}")
        start = len(self.lines)
        for _ in range(self.rng.randrange(1, 4)):
            self.rng.choice([self.straight, self.branch, self.pointer, self.jump])()
        self.emit("addi x29,x29,-1")
        self.emit(f"bne x29,x0,.-{4*(len(self.lines) - start)}")

    def stop(self, cause):
        rng = self.rng
        last = {1: [f".word 0x{rng.choice([0xffffffff, 0, 0x04000033, 0x2063, 0x30001073]):x}"],
                2: ["lui x30,0x8", f"jalr {self.reg()},{4*rng.randrange(64)}(x30)"],
                3: [rng.choice(["jal x1,.+6", "beq x0,x0,.+6", "jalr x1,6(x0)"])],
                4: ["lui x30,0x18", f"lw {self.reg()},0(x30)"],
                5: [rng.choice(["lw x1,2(x31)", "lh x2,3(x31)", "lhu x3,1(x31)"])],
                6: [f"{rng.choice(['sw', 'sb'])} {self.reg()},-4(x31)"],
                7: [rng.choice(["sw x1,1(x31)", "sh x2,3(x31)"])],
                8: ["ecall"], 9: ["ebreak"]}[cause]
        # Long work ahead of the fault, visible side effects right behind it.
        self.emit(self.simple(), f"div {self.reg()},{self.reg()},{self.reg()}", self.simple(),
                  *last, f"sw {self.reg()},0(x31)", f"mul {self.reg()},{self.reg()},{self.reg()}",
                  f"sw {self.reg()},4(x31)", "jal x0,.-8")

    def program(self, seed):
        self.emit("lui x31,0x10")
        for reg in [*POOL, 28, 30]:
            self.emit(*hazards.li(reg, self.value()))
        for _ in range(100):
            self.rng.choices([self.straight, self.branch, self.pointer, self.jump, self.loop],
                             [5, 5, 4, 3, 3])[0]()
            if self.rng.random() < .15:
                self.emit(*hazards.li(self.rng.choice(POOL), self.value()))
        self.stop(1 + seed % 9)
        return self.lines


def prepare(first, seeds):
    lab02.directed = lambda: ((f"seed_{HAZARD + n}", Generator(n).program(n))
                              for n in range(first, first + seeds))
    lab02.prepare(first, seeds, None)


def check():
    names = json.loads(Path("cases.json").read_text())
    ops, stops, bins, taken = Counter(), Counter(), set(), Counter()

    def kind(name):
        return "hazard-heavy" if int(name[5:]) >= HAZARD else "lab02"

    for name, events, _ in compare(names, kind, 10000):
        cause = events[-1][1]
        wanted = 1 + (int(name[5:]) - HAZARD) % 9 if kind(name) == "hazard-heavy" else 9
        if cause != wanted:
            raise SystemExit(f"{name} stopped with cause {cause}, expected {wanted}")
        stops[STOPS[cause]] += 1
        for _, pc, word, following, *_ in events[:-1]:
            op = decode(word)
            ops[op] += 1
            if op in lab02.BRANCHES:
                taken[op, following != pc + 4] += 1
        hazards.dependences(events[:-1], bins)
    print(f"mnemonics {len(ops)}/{len(NORMAL)}, branch outcomes {len(taken)}/12, "
          f"stop causes {len(stops)}/9, M instructions {sum(ops[op] for op in lab02.M_OPS)}")
    # Task 03.17 requires every one of these. Here they only describe the seeds.
    for title, wanted in hazards.required():
        print(f"random dependences {title}: {len(wanted & bins)}/{len(wanted)}")
    # Single-seed reruns are for debugging. The full set must reach every class.
    if len(names) >= 100 and (set(ops) != NORMAL or len(taken) != 12 or len(stops) != 9):
        raise SystemExit("Missing random coverage")
    print(f"PASS: RV32IM random differential, {len(names)} programs")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=["prepare", "check"])
    parser.add_argument("--first", type=int, default=0)
    parser.add_argument("--seeds", type=int, default=100)
    options = parser.parse_args()
    if options.command == "prepare":
        prepare(options.first, options.seeds)
    else:
        check()
