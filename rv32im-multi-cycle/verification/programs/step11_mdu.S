    .option norvc
    .option norelax
    .text
    .globl _start
_start:
    addi x1,x0,-13
    addi x2,x0,3
    addi x3,x0,-1
    lui  x4,0x80000
    mul    x5,x1,x2
    div    x6,x5,x2       # consumes the preceding product
    mulh   x7,x1,x3
    mulhsu x8,x1,x3
    mulhu  x9,x1,x3
    divu   x10,x1,x2
    rem    x11,x1,x2
    remu   x12,x1,x4
    div    x13,x1,x0
    divu   x14,x1,x0
    rem    x15,x1,x0
    remu   x16,x1,x0
    div    x17,x4,x3
    rem    x18,x4,x3
    div    x19,x1,x2
    mul    x0,x19,x2
    add    x20,x19,x11
    ebreak
    .org 0x7ffc
    ebreak
    .data
    .org 0x7ffc
    .word 0
