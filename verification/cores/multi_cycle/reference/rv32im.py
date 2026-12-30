"""Byte-addressed RV32IM interpreter for the Lab 02 EEI. No RTL imports."""
from pathlib import Path

MASK = 0xffffffff
BASE = 0x10000
LIMIT = BASE + 32768
REG = "add sll slt sltu xor srl or and".split()
IMM = "addi slli slti sltiu xori srli ori andi".split()
MULT = "mul mulh mulhsu mulhu".split()
DIV = "div divu rem remu".split()
BR = "beq bne - - blt bge bltu bgeu".split()
LOAD = "lb lh lw - lbu lhu - -".split()
STORE = "sb sh sw - - - - -".split()
NORMAL = set(REG + IMM + MULT + DIV + BR + LOAD + STORE +
             "sub sra srai lui auipc jal jalr fence".split()) - {"-"}


def sx(value, bits=32):
    top = 1 << (bits-1)
    return (value ^ top) - top


def m_value(op, a, b):
    if op in MULT:
        left = sx(a) if op in ("mulh","mulhsu") else a
        right = sx(b) if op == "mulh" else b
        return (left*right >> (0 if op == "mul" else 32)) & MASK, 10
    rem = op in ("rem","remu")
    if b == 0:
        return (a if rem else MASK), 6
    if op in ("divu","remu"):
        return (a % b if rem else a // b), 39
    if a == 0x80000000 and b == MASK:
        return (0 if rem else a), 6
    left, right = sx(a), sx(b)
    q = abs(left) // abs(right)
    if (left < 0) != (right < 0):
        q = -q
    return (left - q*right if rem else q) & MASK, 39


def decode(word):
    opcode, f, high = word & 127, (word >> 12) & 7, word >> 25
    if opcode == 0x33:
        if high == 0:
            return REG[f]
        if high == 1:
            return (MULT+DIV)[f]
        if high == 32 and f in (0,5):
            return "sub" if f == 0 else "sra"
    if opcode == 0x13:
        if f not in (1,5) or high == 0:
            return IMM[f]
        if high == 32 and f == 5:
            return "srai"
    if opcode == 3:
        return LOAD[f]
    if opcode == 0x23:
        return STORE[f]
    if opcode == 0x63:
        return BR[f]
    if opcode == 0x67 and not f:
        return "jalr"
    if opcode == 15 and not f:
        return "fence"
    if word in (0x73,0x100073):
        return "ecall" if word == 0x73 else "ebreak"
    return {0x37:"lui",0x17:"auipc",0x6f:"jal"}.get(opcode,"-")


def words(name, section):
    return [int(line,16) for line in Path(f"{name}.{section}.hex").read_text().splitlines()]


class Machine:
    def __init__(self, name):
        self.code = words(name,"imem")
        self.mem = words(name,"dmem")
        self.regs = [0] + [None]*31
        self.pc = 0
        self.order = 0
        self.previous = None
        self.last_rd = 0

    def step(self, bins):
        pc, r, order = self.pc, self.regs, self.order
        valid = pc < 32768
        w = self.code[pc//4] if pc//4 < len(self.code) else 0
        op = decode(w)
        dst, rs, rt = (w>>7)&31, (w>>15)&31, (w>>20)&31
        i = sx(w>>20,12)
        s = sx((w>>25)<<5 | dst,12)
        u = w & 0xfffff000
        a, b = r[rs], r[rt]
        nxt, cycles = pc+4, 5
        addr = rm = wm = raw = data = cause = 0
        value = None
        if not valid:
            cause, addr, cycles = 2, pc, 1
        elif op in ("-","ecall","ebreak"):
            cause, cycles = {"-":1,"ecall":8,"ebreak":9}[op], 3
        elif op in ("auipc","lui"):
            value = u + (pc if op == "auipc" else 0)
            bins.add(("U",u>>12))
        elif op in MULT + DIV:
            value, cycles = m_value(op,a,b)
            bins.add((op,a,b,value))
            if self.previous in MULT and op in DIV:
                bins.add("mul_div")
        elif op in REG + IMM + ["sub","sra","srai"]:
            if w & 0x7f == 0x13:
                b = i & MASK
                bins.add(("I",i))
            elif op in ("sll","sra","srl"):
                bins.add((op,b))
            shift = b & 31
            value = {"add":a+b,"sub":a-b,"sll":a<<shift,"sra":sx(a)>>shift,
                     "srl":a>>shift,"or":a|b,"and":a&b,"xor":a^b,
                     "slt":int(sx(a)<sx(b)),"sltu":int(a<b)}[op.replace("i","")]
            if value > MASK or value < -2147483648:
                bins.add("wrap")
            if w & 127 == 0x33:
                if a in (0,1,MASK,0x80000000,0x7fffffff,0xaaaaaaaa,0x55555555):
                    bins.add(("alu",a))
                if b in (0,1,MASK,0x80000000,0x7fffffff,0xaaaaaaaa,0x55555555):
                    bins.add(("alu",b))
                if rs == rt: bins.add("same_sources")
                if dst == rt: bins.add("rd_rs2")
            if dst == rs: bins.add("rd_rs1")
            if self.last_rd and rs == self.last_rd: bins.add("dependent")
        elif op in BR:
            offset = sx(((w>>31)<<12) | ((w>>7&1)<<11) | ((w>>25&63)<<5) | (w>>8&15)<<1,13)
            taken = {"beq":a==b,"bne":a!=b,"blt":sx(a)<sx(b),"bge":sx(a)>=sx(b),
                     "bltu":a<b,"bgeu":a>=b}[op]
            bins.add(("B",offset))
            if taken:
                nxt = pc + offset
            elif offset & 2:
                bins.add("untaken_bad_target")
            if nxt % 4 == 0:
                bins.add((op,taken))
                if taken: bins.add("forward" if offset > 0 else "backward")
        elif op == "jal":
            offset = sx(((w>>31)<<20) | (w & 0xff000) | ((w>>20&1)<<11) | (w>>21&1023)<<1,21)
            bins.add(("J",offset))
            nxt, value = pc+offset, pc+4
            if dst == 0: bins.add("discard_link")
        elif op == "jalr":
            nxt, value = (a+i) & ~1, pc+4
            if (a+i)&1 and nxt%4==0: bins.add("mask_bit0")
            if dst == rs and dst and nxt%4==0: bins.add("jalr_same")
        elif op in LOAD + STORE:
            write = op in STORE
            addr = (a + (s if write else i)) & MASK
            size = 1 << (w>>12 & 3)
            if addr % size or not BASE <= addr < LIMIT:
                cause, cycles = (5 if addr%size else 4) + 2*write, 4
            else:
                lane = addr % 4
                index = (addr-BASE)//4
                mask = ((1<<size)-1) << lane
                bits = (1<<(8*size))-1
                bins.add((op,lane))
                bins.add(("addr",addr))
                if write:
                    wm = mask
                    bins.add(("S",s))
                    data = (b & bits) << (8*lane)
                    self.mem[index] = (self.mem[index] & ~(bits << (8*lane))) | data
                else:
                    cycles, rm = 7, mask
                    raw = self.mem[index] & (bits << (8*lane))
                    part = raw >> (8*lane)
                    value = part if op.endswith("u") else sx(part,size*8)
        elif op == "fence":
            cycles = 3
        else:
            raise ValueError(op)
        nxt &= MASK
        if nxt % 4:
            cause, addr, cycles = 3, nxt, 5 if op in BR else 4
        if cause:
            bins.add(("fault",cause))
            if valid: bins.add(("stop",op))
            return [cycles,"halt",order,cause,pc,w,addr,int(valid)]
        bins.add(op)
        rd = dst if value is not None else 0
        if value is not None:
            bins.add(("rd",rd))
            if rd: r[rd] = value & MASK
        self.last_rd, self.previous = rd, op
        self.pc = nxt
        self.order += 1
        return [cycles,order,pc,w,nxt,int(rd!=0),rd,r[rd],addr,rm,wm,raw,data]
