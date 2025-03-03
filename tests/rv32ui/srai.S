// srai.S -- rv32ui SRAI instruction test (arithmetic shift-right immediate)
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_IMM_OP( 2, srai, 0x80000000, 0x80000000, 0)
    TEST_IMM_OP( 3, srai, 0xc0000000, 0x80000000, 1)
    TEST_IMM_OP( 4, srai, 0xff000000, 0x80000000, 7)
    TEST_IMM_OP( 5, srai, 0xfffe0000, 0x80000000, 14)
    TEST_IMM_OP( 6, srai, 0xffffffff, 0x80000000, 31)
    TEST_IMM_OP( 7, srai, 0x00ffffff, 0x7fffffff, 7)   // positive -> like SRLI
    TEST_IMM_OP( 8, srai, 0x00000000, 0x7fffffff, 31)
    TEST_IMM_OP( 9, srai, 0xffffffff, 0xffffffff, 5)   // -1 stays -1
TEST_SUITE_END
