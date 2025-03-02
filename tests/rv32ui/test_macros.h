// test_macros.h
// Self-checking test macros for the rv32ui per-instruction suite.
//
// PROVENANCE / DESIGN
// -------------------
// These macros are an independent reimplementation in the *style* of the
// official riscv-tests `riscv-tests/isa/macros/scalar/test_macros.h`
// (TEST_RR_OP / TEST_IMM_OP / TEST_LD_OP / TEST_BR2_OP, the numbered-testcase
// and pass/fail convention). They are written from scratch here so the suite
// builds fully offline with no external repo, env headers, or tohost/fromhost
// memory map. The official framework signals completion by writing `tohost`;
// this project instead uses the ECALL-halt protocol defined below.
//
// PASS/FAIL PROTOCOL
// ------------------
//   - Each TEST_* macro computes a result, compares it to an expected value,
//     and on mismatch loads the failing test number into TESTNUM (gp/x3) and
//     branches to the `fail` label.
//   - `fail`  : a0 = (testnum << 1) | 1   (nonzero, odd) then ECALL.
//   - `pass`  : a0 = 0                      then ECALL.
// The testbench halts on ECALL and reads a0: 0 = pass, nonzero = which test
// failed. The lockstep ISS independently checks every instruction regardless.
//
// TESTNUM lives in gp (x3); test bodies must not clobber gp.

#ifndef RV32UI_TEST_MACROS_H
#define RV32UI_TEST_MACROS_H

//------------------------------------------------------------------------
// Test suite prologue / epilogue
//------------------------------------------------------------------------

#define TEST_SUITE_BEGIN          \
    .section .text.init, "ax";    \
    .globl _start;                \
_start:                           \
    li gp, 0;

// Epilogue with the pass/fail handlers. Placed once at the end of each suite.
#define TEST_SUITE_END            \
    j pass;                       \
fail:                             \
    slli a0, gp, 1;               \
    ori  a0, a0, 1;               \
    ecall;                        \
pass:                             \
    li a0, 0;                     \
    ecall;

// Set the current test number (kept in gp).
#define TEST_CASE_NUM(n) li gp, n;

//------------------------------------------------------------------------
// Core check: if (got != expected) fail.
//   t0 = got, t1 = expected
//------------------------------------------------------------------------
#define CHECK_EQ(num, got_reg, expected_imm) \
    TEST_CASE_NUM(num);                       \
    li   t1, expected_imm;                    \
    bne  got_reg, t1, fail;

//------------------------------------------------------------------------
// Register-register ALU op:  result = rs1 OP rs2
//------------------------------------------------------------------------
#define TEST_RR_OP(num, inst, expected, val1, val2) \
    TEST_CASE_NUM(num);                              \
    li   t2, val1;                                   \
    li   t3, val2;                                   \
    inst t0, t2, t3;                                 \
    li   t1, expected;                               \
    bne  t0, t1, fail;

//------------------------------------------------------------------------
// Register-immediate ALU op:  result = rs1 OP imm
//------------------------------------------------------------------------
#define TEST_IMM_OP(num, inst, expected, val1, imm) \
    TEST_CASE_NUM(num);                              \
    li   t2, val1;                                   \
    inst t0, t2, imm;                                \
    li   t1, expected;                               \
    bne  t0, t1, fail;

//------------------------------------------------------------------------
// Branch taken:  the two operands satisfy the condition -> must jump.
// Branch not-taken: the condition fails -> must fall through.
//------------------------------------------------------------------------
#define TEST_BR2_TAKEN(num, inst, val1, val2) \
    TEST_CASE_NUM(num);                        \
    li   t2, val1;                             \
    li   t3, val2;                             \
    inst t2, t3, 1f;                           \
    j    fail;          /* branch should have been taken */ \
1:

#define TEST_BR2_NOTTAKEN(num, inst, val1, val2) \
    TEST_CASE_NUM(num);                           \
    li   t2, val1;                                \
    li   t3, val2;                                \
    inst t2, t3, 1f;                              \
    j    2f;            /* correct: fell through */ \
1:                                                \
    j    fail;          /* branch wrongly taken */ \
2:

//------------------------------------------------------------------------
// Load op: store `stval` to scratch with `st`, read back with `ld`, compare.
//   e.g. TEST_LD_OP(1, lw, sw, expected, 0, val)
//------------------------------------------------------------------------
#define TEST_LD_OP(num, ld_inst, st_inst, expected, offset, stval) \
    TEST_CASE_NUM(num);                                             \
    la   t3, test_scratch;                                         \
    li   t2, stval;                                               \
    st_inst t2, offset(t3);                                       \
    ld_inst t0, offset(t3);                                       \
    li   t1, expected;                                            \
    bne  t0, t1, fail;

#endif  // RV32UI_TEST_MACROS_H
