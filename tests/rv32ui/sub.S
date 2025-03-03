// sub.S -- rv32ui SUB instruction test
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_RR_OP( 2, sub, 0x00000000, 0x00000000, 0x00000000)
    TEST_RR_OP( 3, sub, 0x00000000, 0x00000001, 0x00000001)
    TEST_RR_OP( 4, sub, 0xfffffffc, 0x00000003, 0x00000007)
    TEST_RR_OP( 5, sub, 0x00000001, 0x00000000, 0xffffffff)
    TEST_RR_OP( 6, sub, 0x00000000, 0xffffffff, 0xffffffff)
    TEST_RR_OP( 7, sub, 0x80000000, 0x7fffffff, 0xffffffff)
    TEST_RR_OP( 8, sub, 0x7fffffff, 0x80000000, 0x00000001)
    TEST_RR_OP( 9, sub, 0xfffffffe, 0x7fffffff, 0x80000001)
TEST_SUITE_END
