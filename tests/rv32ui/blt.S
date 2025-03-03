// blt.S -- rv32ui BLT instruction test (signed less-than)
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_BR2_TAKEN(    2, blt,  0,  1)
    TEST_BR2_TAKEN(    3, blt, -1,  1)
    TEST_BR2_TAKEN(    4, blt, -2, -1)
    TEST_BR2_TAKEN(    5, blt, 0x80000000, 0x7fffffff)   // INT_MIN < INT_MAX
    TEST_BR2_NOTTAKEN( 6, blt,  1,  0)
    TEST_BR2_NOTTAKEN( 7, blt,  1, -1)
    TEST_BR2_NOTTAKEN( 8, blt, -1, -1)
    TEST_BR2_NOTTAKEN( 9, blt, 0x7fffffff, 0x80000000)
TEST_SUITE_END
