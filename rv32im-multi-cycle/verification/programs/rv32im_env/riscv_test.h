// User-mode riscv-tests adapter for Lab 02's Harvard memory and debug stops.
#ifndef LAB02_RISCV_TEST_H
#define LAB02_RISCV_TEST_H
#define RVTEST_RV32U
#define TESTNUM x28
#define RVTEST_CODE_BEGIN .option norvc; .option norelax; .text; .global _start; _start:
#define RVTEST_CODE_END ecall
#define RVTEST_PASS ebreak
#define RVTEST_FAIL ecall
#define RVTEST_DATA_BEGIN .balign 16; begin_signature:
#define RVTEST_DATA_END end_signature:
#endif
