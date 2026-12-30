# Independent microbenchmark. Test signed and unsigned interpretations of
# the same operands 64 times. No exceptional or zero-divisor fast path.
.section .text.start,"ax",@progbits
.globl _start
_start:
    li t0, 0x17f00
    li t1, -1234567
    li t2, 37
    li a1, -33366
    li a2, -25
    li a3, 116046830
    li a4, 19
    li a5, 64
    lw t3, 0(t0)
1:  div  t4, t1, t2
    bne  t4, a1, 2f
    rem  t4, t1, t2
    bne  t4, a2, 2f
    divu t4, t1, t2
    bne  t4, a3, 2f
    remu t4, t1, t2
    bne  t4, a4, 2f
    addi a5, a5, -1
    bnez a5, 1b
    lw t5, 0(t0)
    bgeu t3, t5, 2f
    sw zero, 20(t0)
    ebreak
2:  sw t2, 20(t0)
    ebreak
