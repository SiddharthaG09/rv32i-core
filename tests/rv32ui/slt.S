// slt.S -- rv32ui SLT instruction test (signed set-less-than)
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_RR_OP( 2, slt, 0, 0x00000000, 0x00000000)
    TEST_RR_OP( 3, slt, 1, 0x00000000, 0x00000001)
    TEST_RR_OP( 4, slt, 0, 0x00000001, 0x00000000)
    TEST_RR_OP( 5, slt, 1, 0xffffffff, 0x00000001)   // -1 < 1
    TEST_RR_OP( 6, slt, 0, 0x00000001, 0xffffffff)   // 1 < -1 ? no
    TEST_RR_OP( 7, slt, 1, 0x80000000, 0x7fffffff)   // INT_MIN < INT_MAX
    TEST_RR_OP( 8, slt, 0, 0x7fffffff, 0x80000000)
    TEST_RR_OP( 9, slt, 0, 0xffffffff, 0xffffffff)   // -1 < -1 ? no
TEST_SUITE_END
