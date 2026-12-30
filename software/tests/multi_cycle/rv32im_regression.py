"""Prepare RV32IM ELF/HEX cases or check their pre-edge RTL traces."""
import argparse
import json
import sys
from collections import Counter
from pathlib import Path

from rv32im_cases import prepare

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "verification/cores/multi_cycle/reference"))
from rv32im import Machine, NORMAL, BASE, MULT, DIV, MASK, BR, LOAD, STORE, decode

# Exclude unreachable internal-error injections, reset edges and the unit-only
# START stall: the single-issue Core cannot arrive at START with another op busy.
EDGES = {
    0:{1,19}, 1:{2}, 2:{0,3,4,5,7,8,9,17,19}, 3:{13}, 4:{10,12,19},
    5:{6}, 6:{0,19}, 7:{15,19}, 8:{15,19}, 9:{13}, 10:{11}, 11:{14},
    12:{0}, 13:{0}, 14:{0}, 15:{0}, 16:{0}, 17:{18}, 18:{18,16}, 19:{19}
}
FIELDS = "cycles order pc instr next_pc rd_we rd_addr rd_data addr rmask wstrb rdata wdata".split()
HALT = "cycles halt order cause pc instr addr valid".split()


def matrix():
    groups = {
        "mnemonics": NORMAL,
        "branches": {(op,t) for op in BR if op != "-" for t in (True,False)},
        "faults": {("fault",i) for i in range(1,10)},
        "registers": {("rd",i) for i in range(32)} |
                     {"same_sources","rd_rs1","rd_rs2","dependent","wrap"},
        "alu": {("alu",a) for a in (0,1,MASK,0x80000000,0x7fffffff,0xaaaaaaaa,0x55555555)} |
               {(op,n) for op in ("sll","srl","sra") for n in (0,31,32)},
        "immediates": {(fmt,n) for fmt,lo,hi in [("I",-2048,2047),("S",-2048,2047),
                       ("B",-4096,4094),("U",0x80000,0x7ffff),("J",-1048576,1048574)]
                       for n in (lo,hi)},
        "targets": {"forward","backward","mask_bit0","jalr_same","discard_link","untaken_bad_target"},
        "memory": {(op,lane) for op in set(LOAD + STORE)-{"-"}
                   for lane in range(0,4,{"b":1,"h":2,"w":4}[op[1]])} |
                  {("addr",BASE),("addr",BASE+32767)},
        "m": {"mul_div",("mulh",MASK,MASK,0),("mulhu",MASK,MASK,MASK-1),
              ("mulhsu",MASK,MASK,MASK),("div",1<<31,MASK,1<<31),("rem",1<<31,MASK,0)}
    }
    for op in DIV:
        groups["m"].add((op,13,0,MASK if op.startswith("div") else 13))
    for a,b,q,r in [(13,3,4,1),(-13,3,-4,-1),(13,-3,-4,1),(-13,-3,4,-1)]:
        groups["m"].update([("div",a&MASK,b&MASK,q&MASK),("rem",a&MASK,b&MASK,r&MASK)])
    for op in DIV:
        groups["m"].add((op,(-13)&MASK,0,MASK if op.startswith("div") else (-13)&MASK))
    groups["m"].update({("divu",1<<31,MASK,0),("remu",1<<31,MASK,1<<31),
                        ("div",1<<31,1,1<<31),("rem",1<<31,1,0)})
    return groups


def compare(trace, idx, name, m, events):
    pc = m.pc
    expected = m.step(events)
    row = trace.readline().split()
    halt = expected[1] == "halt"
    fields = HALT if halt else FIELDS
    try:
        if len(row) != len(expected)+1 or int(row[0]) != idx:
            raise ValueError("case or event length")
        for pos, (key, value, token) in enumerate(zip(fields,expected,row[1:])):
            if token == "halt" and value == "halt":
                continue
            if int(token,16 if pos else 10) != value:
                raise ValueError(key)
    except ValueError as error:
        word = expected[5] if halt else expected[3]
        raise ValueError(f"{name} PC={pc:08x} {decode(word)} order={m.order-int(not halt)} "
                         f"{error} expected={expected} actual={row}") from error
    return expected


def check():
    names = json.loads(Path("cases.json").read_text())
    coverage, totals, op_counts, causes = set(), Counter(), Counter(), Counter()
    with open("trace.txt") as trace, open("results.tsv","w") as report:
        print("case\tcommits\tcycles\tcause\tpc",file=report)
        for idx,name in enumerate(names):
            model = Machine(name)
            kind = ("random" if name.startswith("seed_") else
                    "riscv-tests" if name.startswith(("rv32um_","rv32ui_")) else "directed")
            elapsed = 0
            while model.order < 10000:
                event = compare(trace,idx,name,model,coverage)
                if event[1] == "halt":
                    break
                elapsed += event[0]
                op_counts[decode(event[3])] += 1
            else:
                raise ValueError(f"{name} reference timeout")
            if kind != "directed" and event[3] != 9:
                raise ValueError(f"{name} expected EBREAK, got {event}")
            final = {}
            for line in trace:
                if line.strip()=="end":
                    break
                tag, key, value = line.split()
                index = int(key,16)
                if tag!="data" or index in final:
                    raise ValueError(f"{name} bad memory record {line}")
                final[index] = int(value,16)
            else:
                raise ValueError(f"{name} missing end")
            for i,value in enumerate(model.mem):
                if final.pop(i,0) != value:
                    raise ValueError(f"{name} final memory mismatch at {BASE+i*4:08x} expected {value:08x}")
            if final or (name in ("checksum","call_checksum") and model.mem[0] != sum(range(1,11))):
                raise ValueError(f"{name} memory or checksum")
            totals[kind,"cases"] += 1
            totals[kind,"commits"] += model.order
            totals[kind,"cycles"] += elapsed
            causes[event[3]] += 1
            print(name,model.order,elapsed,event[3],hex(model.pc),sep="\t",file=report)
        if trace.read().strip():
            raise ValueError("Surplus trace")
    edges = {}
    for line in Path("edges.txt").read_text().splitlines():
        src,dst,count = map(int,line.split())
        if count <= 0 or (src,dst) in edges:
            raise ValueError(line)
        edges[src,dst] = count
    required = {(s,d) for s in EDGES for d in EDGES[s]}
    if set(edges)!=required:
        raise ValueError(f"missing {required-set(edges)} illegal {set(edges)-required}")
    with open("bins.txt","w") as bins:
        for group, required in matrix().items():
            hits = required & coverage
            print(f"{group}: {len(hits)}/{len(required)}")
            for item in sorted(required,key=str):
                print(group,item,"hit" if item in hits else "MISS",file=bins)
        for op in sorted(op_counts):
            print(op,op_counts[op],file=bins)
    if missing := set.union(*matrix().values()) - coverage:
        raise ValueError(f"Missing bins {sorted(missing,key=str)}")
    print(f"states={len(EDGES)} edges={len(edges)} faults={dict(sorted(causes.items()))}")
    for kind in ("directed","riscv-tests","random"):
        print(kind,*(f"{key}={totals[kind,key]}" for key in ("cases","commits","cycles")))
    if totals["random","cases"] >= 100 and totals["random","commits"] < 100000:
        raise ValueError("Insufficient random retirements")
    print("PASS: RV32IM trace, memory, coverage")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("action",choices=["prepare","check"])
    parser.add_argument("--first",type=int,default=0)
    parser.add_argument("--seeds",type=int,default=100)
    parser.add_argument("--suite")
    args = parser.parse_args()
    try:
        if args.action == "prepare":
            if args.seeds < 0 or args.first < 0:
                parser.error("nonnegative first seed and count required")
            prepare(args.first,args.seeds,args.suite)
        else:
            check()
    except (ValueError,KeyError,TypeError,IndexError) as error:
        Path("first_mismatch.txt").write_text(str(error)+"\n")
        raise
