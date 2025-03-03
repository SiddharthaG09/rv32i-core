// addi.S -- rv32ui ADDI instruction test (12-bit sign-extended immediate)
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_IMM_OP( 2, addi, 0x00000000, 0x00000000, 0x000)
    TEST_IMM_OP( 3, addi, 0x00000002, 0x00000001, 0x001)
    TEST_IMM_OP( 4, addi, 0x0000000a, 0x00000003, 0x007)
    TEST_IMM_OP( 5, addi, 0xfffff800, 0x00000000, -2048)  // most-negative imm
    TEST_IMM_OP( 6, addi, 0x000007ff, 0x00000000, 2047)   // most-positive imm
    TEST_IMM_OP( 7, addi, 0x7ffff7ff, 0x7fffffff, -2048)  // wrap
    TEST_IMM_OP( 8, addi, 0x80000000, 0x7fffffff, 0x001)  // overflow wraps
    TEST_IMM_OP( 9, addi, 0xfffffffe, 0xffffffff, -1)
    TEST_IMM_OP(10, addi, 0x00000000, 0xffffffff, 0x001)  // -1 + 1
TEST_SUITE_END
