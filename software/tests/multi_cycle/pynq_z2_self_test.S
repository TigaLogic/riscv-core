    .option norvc
    .option norelax
    .text
    .globl _start

    .macro check reg, value
    li t6, \value
    bne \reg, t6, fail
    .endm

_start:
    # Initialize all operands used by the self-test.
    lui s0, 0x10                # DMEM base 0x10000
    li s1, -7
    li s2, 3
    li s3, -1
    li s4, 31

    add t0, s1, s2
    check t0, -4
    sub t0, s2, s1
    check t0, 10
    and t0, s1, s2
    check t0, 1
    or t0, s1, s2
    check t0, -5
    xor t0, s1, s2
    check t0, -6
    sll t0, s2, s4
    check t0, 0x80000000
    srl t0, s3, s4
    check t0, 1
    sra t0, s3, s4
    check t0, -1
    slt t0, s1, s2
    check t0, 1
    sltu t0, s1, s2
    check t0, 0

    addi t0, s1, 9
    check t0, 2
    andi t0, s3, 85
    check t0, 85
    ori t0, s2, 64
    check t0, 67
    xori t0, s3, 85
    check t0, -86
    slli t0, s2, 31
    check t0, 0x80000000
    srli t0, s3, 31
    check t0, 1
    srai t0, s3, 31
    check t0, -1
    slti t0, s1, 0
    check t0, 1
    sltiu t0, s2, -1
    check t0, 1
    lui t0, 0x12345
    check t0, 0x12345000
auipc_test:
    auipc t0, 0
    lui t6, %hi(auipc_test)
    addi t6, t6, %lo(auipc_test)
    bne t0, t6, fail

    li t0, 0x80ff7f01
    sw t0, 0(s0)
    lb t1, 3(s0)
    check t1, -128
    lbu t1, 3(s0)
    check t1, 128
    lh t1, 2(s0)
    check t1, -32513
    lhu t1, 2(s0)
    check t1, 0x80ff
    lw t1, 0(s0)
    check t1, 0x80ff7f01
    sb s2, 1(s0)
    sh s3, 2(s0)
    lw t1, 0(s0)
    check t1, 0xffff0301
    addi x0, s2, 1
    bne x0, x0, fail
    check x0, 0

    # Every branch type must be taken once and untaken once.
    beq s1, s1, 1f
    j fail
1:  beq s1, s2, fail
    bne s1, s2, 1f
    j fail
1:  bne s1, s1, fail
    blt s1, s2, 1f
    j fail
1:  blt s2, s1, fail
    bge s2, s1, 1f
    j fail
1:  bge s1, s2, fail
    bltu s2, s1, 1f
    j fail
1:  bltu s1, s2, fail
    bgeu s1, s2, 1f
    j fail
1:  bgeu s2, s1, fail

    # Loop, subroutine, link and odd JALR address.
    li s5, 5
    li s6, 0
loop:
    add s6, s6, s5
    addi s5, s5, -1
    bne s5, x0, loop
    jal ra, function
returned:
    check s6, 16

    # Back-to-back RAW dependencies and all M operations.
    mul t0, s1, s2
    div t1, t0, s2
    rem t2, t1, s2
    check t0, -21
    check t1, -7
    check t2, -1
    mulh t0, s1, s2
    check t0, -1
    mulhsu t0, s1, s3
    check t0, -7
    mulhu t0, s3, s3
    check t0, -2
    divu t0, s3, s2
    check t0, 0x55555555
    remu t0, s3, s2
    check t0, 0
    mul x0, s2, s2
    check x0, 0

    li t3, 0x80000000
    div t0, t3, s3
    check t0, 0x80000000
    rem t0, t3, s3
    check t0, 0
    div t0, s1, x0
    check t0, -1
    divu t0, s3, x0
    check t0, -1
    rem t0, s1, x0
    check t0, -7
    remu t0, s3, x0
    check t0, -1

    # MDU-to-store-to-load-to-MDU and final memory signature.
    mul t0, s1, s2
    sw t0, 4(s0)
    lw t1, 4(s0)
    div t2, t1, s2
    check t2, -7
    # Store each address at power-of-two offsets and at the last word, then
    # read them back. An address-line fault makes two locations alias.
    li s7, 4
    li s8, 0x8000
walk_write:
    add t0, s0, s7
    sw t0, 0(t0)
    slli s7, s7, 1
    bne s7, s8, walk_write
    add t0, s0, s8
    sw t0, -4(t0)
    li s7, 4
walk_read:
    add t0, s0, s7
    lw t1, 0(t0)
    bne t1, t0, fail
    slli s7, s7, 1
    bne s7, s8, walk_read
    add t0, s0, s8
    lw t1, -4(t0)
    bne t1, t0, fail
    lbu t1, -1(t0)              # last byte of the window
    check t1, 0

    li t0, 0x600dcafe
    sw t0, 40(s0)
    fence iorw, iorw
    lw x31, 40(s0)
    ebreak
fail:
    li t0, 0xbad00bad
    sw t0, 40(s0)
    lw x31, 40(s0)
    ebreak
function:
    lui t6, %hi(returned)
    addi t6, t6, %lo(returned)
    bne ra, t6, fail
    addi s6, s6, 1
    jalr x0, 1(ra)
