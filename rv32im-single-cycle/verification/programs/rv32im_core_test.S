    .option norvc
    .option norelax
    .text
    .globl _start
_start:
    lui   x1, 0x1                 # DMEM base 0x1000
    auipc x2, 0
    addi  x3, x0, -1
    addi  x4, x0, 7
    addi  x5, x0, 3
    addi  x6, x0, 31

    add   x7, x4, x5
    sub   x8, x5, x4
    and   x9, x4, x5
    or    x10, x4, x5
    xor   x11, x4, x5
    sll   x12, x5, x6
    srl   x13, x3, x6
    sra   x14, x3, x6
    slt   x15, x3, x4
    sltu  x16, x3, x4

    addi  x17, x4, -9
    andi  x18, x3, 0x55
    ori   x19, x5, 0x40
    xori  x20, x3, 0x55
    slli  x21, x5, 31
    srli  x22, x3, 31
    srai  x23, x3, 31
    slti  x24, x3, 0
    sltiu x25, x4, -1

    lui   x26, 0x80ff8
    addi  x26, x26, -255          # 0x80ff7f01
    sw    x26, 0(x1)
    lb    x7, 3(x1)
    lbu   x8, 3(x1)
    lh    x9, 2(x1)
    lhu   x10, 2(x1)
    lw    x11, 0(x1)
    sb    x4, 1(x1)
    sh    x3, 2(x1)
    lw    x12, 0(x1)
    sw    x12, 4(x1)
    addi  x0, x4, 1              # x0 write is suppressed
    addi  x31, x0, 0

    # Each branch condition is exercised both ways. Skipped instructions
    # would modify x31, and the trace oracle checks the actual path.
    beq   x4, x4, beq_taken
    addi  x31, x31, 1
beq_taken:
    beq   x4, x5, unexpected_path
    bne   x4, x5, bne_taken
    addi  x31, x31, 2
bne_taken:
    bne   x4, x4, unexpected_path
    blt   x3, x4, blt_taken
    addi  x31, x31, 4
blt_taken:
    blt   x4, x3, unexpected_path
    bge   x4, x3, bge_taken
    addi  x31, x31, 8
bge_taken:
    bge   x3, x4, unexpected_path
    bltu  x4, x3, bltu_taken
    addi  x31, x31, 16
bltu_taken:
    bltu  x3, x4, unexpected_path
    bgeu  x3, x4, bgeu_taken
    addi  x31, x31, 32
bgeu_taken:
    bgeu  x4, x3, unexpected_path

    addi  x27, x0, 5
    addi  x28, x0, 0
loop:
    add   x28, x28, x27
    addi  x27, x27, -1
    bne   x27, x0, loop
    jal   x29, function_one
    addi  x30, x0, 0xe8
    addi  x6, x0, 2
    mul   x30, x30, x6          # MDU result becomes JALR base
    jalr  x29, 1(x30)           # link register, then clear target bit 0
    sw    x28, 8(x1)            # loop sum 15 + two calls = 18
    sw    x31, 12(x1)
    # Mixed RV32I/M dependencies and architectural special cases.
    addi  x7, x0, -7
    addi  x8, x0, 3
    mul   x9, x7, x8            # -21
    div   x10, x9, x8           # immediate RAW from MUL, -7
    rem   x11, x10, x8          # RAW from DIV, -1
    mulh  x12, x7, x8           # signed high word
    mulhsu x13, x7, x3          # signed -7 times unsigned 0xffffffff
    mulhu x14, x3, x3           # 0xfffffffe
    divu  x15, x3, x8           # 0x55555555
    remu  x16, x3, x8           # 0
    mul   x0, x8, x8            # architectural x0 protection
    addi  x17, x10, 7
    bne   x17, x0, unexpected_path
    sw    x9, 16(x1)            # store result of MDU
    lw    x18, 16(x1)
    div   x19, x18, x8          # load-to-MDU dependency
    bne   x19, x7, unexpected_path

    lui   x20, 0x80000
    div   x21, x20, x3          # INT_MIN / -1 overflow
    rem   x22, x20, x3
    div   x23, x7, x0           # signed divide by zero
    divu  x24, x3, x0           # unsigned divide by zero
    rem   x25, x7, x0
    remu  x26, x3, x0
    sw    x21, 20(x1)
    sw    x22, 24(x1)
    sw    x23, 28(x1)
    sw    x25, 32(x1)
    mul   x6, x8, x4            # 21
    addi  x6, x6, 15           # 36
    add   x6, x1, x6
    sw    x14, 0(x6)            # raw ALU address, MDU-derived base/data
    lw    x27, 0(x6)
    bne   x27, x14, unexpected_path
    fence iorw, iorw
    ebreak
unexpected_path:
    .word 0

    .org 0x1c0
function_one:
    addi  x28, x28, 1
    jalr  x0, 0(x29)
    .org 0x1d0
function_two:
    addi  x28, x28, 2
    addi  x29, x29, 1           # the return address is intentionally odd
    jalr  x0, 0(x29)

    .org 0x200
    addi  x5, x0, 17
    ecall

    .org 0x220
    addi  x5, x0, 17
    .word 0

    .org 0x240
    addi  x5, x0, 17
    mul   x5, x5, x5            # legal M instruction commits
    .word 0x040002b3            # reserved OP funct7=0000010

    .org 0x260
    addi  x5, x0, 17
    .word 0x300012f3            # CSRRW x5,mstatus,x0 (unsupported)

    .org 0x280
    jal   x5, end_of_imem

    .org 0x2a0
    .word 0x00000163            # BEQ x0,x0,+2 (taken, misaligned target)

    .org 0x2c0
    .word 0x00001163            # BNE x0,x0,+2 (untaken, no target fault)
    addi  x5, x0, 5
    ebreak

    .org 0x2e0
    addi  x5, x0, 17
    .word 0x002002ef            # JAL x5,+2 (misaligned target)

    .org 0x300
    addi  x1, x0, 3
    addi  x5, x0, 17
    jalr  x5, 0(x1)             # clears bit 0, bit 1 still set

    .org 0x320
    lui   x1, 0x1
    addi  x5, x0, 17
    lw    x5, 2(x1)

    .org 0x340
    lui   x1, 0x1
    addi  x5, x0, 0x55
    sw    x5, 0(x1)
    addi  x5, x0, -1
    sh    x5, 1(x1)

    .org 0x360
    lui   x1, 0x1
    addi  x5, x0, 17
    lw    x5, 1024(x1)

    .org 0x380
    lui   x1, 0x1
    addi  x5, x0, 0x55
    sw    x5, 0(x1)
    addi  x5, x0, -1
    sw    x5, 1024(x1)          # truncated index aliases word zero

    .org 0x3a0
    lui   x1, 0x1
    sw    x0, 0(x1)
    sh    x0, 1025(x1)          # both alignment and access errors

    .org 0x3c0
    lui   x1, 0x1
    sw    x0, 0(x1)
    .word 0x0000b023            # reserved store funct3=011

    .org 0x3e0
    lui   x1, 0x1
    addi  x5, x0, 17
    lh    x5, 1(x1)

    .org 0x3ec
    lui   x1, 0x1
    sw    x0, 0(x1)
    sw    x1, 2(x1)             # misaligned word store

    .org 0x400
end_of_imem:
