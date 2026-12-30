    .option norvc
    .option norelax
    .text
    .globl _start
_start:
    lui   x1, 0x10            # DMEM window, byte address 0x10000
    auipc x2, 1
    addi  x3, x0, -1
    add   x4, x2, x3
    lw    x5, 0(x1)
    lb    x6, 3(x1)
    lbu   x7, 2(x1)
    lh    x8, 2(x1)
    lhu   x9, 2(x1)
    sw    x5, 4(x1)
    sb    x4, 5(x1)
    sh    x2, 6(x1)
    lw    x10, 4(x1)
    beq   x5, x10, fail
    bne   x5, x10, jump
fail:
    ecall
jump:
    jal   x11, indirect
back:
    fence iorw, iorw
    jal   x0, boundary
indirect:
    jalr  x12, 1(x11)         # clear bit zero, return to back
boundary:
    addi  x0, x0, 1
    lui   x13, 0x18
    lbu   x14, -1(x13)
    lw    x15, -4(x13)
    ebreak
    .org 0x7ffc
    ebreak

    .data
    .word 0x80ff7f01, 0xa5a55a5a
    .org 0x7ffc
    .word 0x89abcd80
