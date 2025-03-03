// slti.S -- rv32ui SLTI instruction test (signed, immediate)
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_IMM_OP( 2, slti, 0, 0x00000000, 0x000)
    TEST_IMM_OP( 3, slti, 1, 0x00000000, 0x001)
    TEST_IMM_OP( 4, slti, 0, 0x00000001, 0x000)
    TEST_IMM_OP( 5, slti, 1, 0xffffffff, 0x000)   // -1 < 0
    TEST_IMM_OP( 6, slti, 0, 0x00000000, -1)      // 0 < -1 ? no
    TEST_IMM_OP( 7, slti, 1, 0x80000000, 0x7ff)   // INT_MIN < 2047
    TEST_IMM_OP( 8, slti, 1, 0xfffff800, -1)      // -2048 < -1
    TEST_IMM_OP( 9, slti, 0, 0x7fffffff, 0x7ff)
TEST_SUITE_END
