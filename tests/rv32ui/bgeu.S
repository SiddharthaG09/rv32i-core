// bgeu.S -- rv32ui BGEU instruction test (unsigned greater-or-equal)
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_BR2_TAKEN(    2, bgeu, 0x00000001, 0x00000000)
    TEST_BR2_TAKEN(    3, bgeu, 0xffffffff, 0x00000001)   // big >= 1
    TEST_BR2_TAKEN(    4, bgeu, 0x00000001, 0x00000001)   // equal
    TEST_BR2_TAKEN(    5, bgeu, 0x80000000, 0x7fffffff)
    TEST_BR2_NOTTAKEN( 6, bgeu, 0x00000000, 0x00000001)
    TEST_BR2_NOTTAKEN( 7, bgeu, 0x00000001, 0xffffffff)
    TEST_BR2_NOTTAKEN( 8, bgeu, 0x7fffffff, 0x80000000)
TEST_SUITE_END
