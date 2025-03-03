// sltu.S -- rv32ui SLTU instruction test (unsigned set-less-than)
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_RR_OP( 2, sltu, 0, 0x00000000, 0x00000000)
    TEST_RR_OP( 3, sltu, 1, 0x00000000, 0x00000001)
    TEST_RR_OP( 4, sltu, 0, 0x00000001, 0x00000000)
    TEST_RR_OP( 5, sltu, 0, 0xffffffff, 0x00000001)   // big > 1 unsigned
    TEST_RR_OP( 6, sltu, 1, 0x00000001, 0xffffffff)   // 1 < big unsigned
    TEST_RR_OP( 7, sltu, 1, 0x7fffffff, 0x80000000)
    TEST_RR_OP( 8, sltu, 0, 0x80000000, 0x7fffffff)
    TEST_RR_OP( 9, sltu, 0, 0xffffffff, 0xffffffff)
TEST_SUITE_END
