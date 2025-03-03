// bge.S -- rv32ui BGE instruction test (signed greater-or-equal)
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_BR2_TAKEN(    2, bge,  1,  0)
    TEST_BR2_TAKEN(    3, bge,  1, -1)
    TEST_BR2_TAKEN(    4, bge, -1, -1)        // equal -> taken
    TEST_BR2_TAKEN(    5, bge, 0x7fffffff, 0x80000000)
    TEST_BR2_NOTTAKEN( 6, bge,  0,  1)
    TEST_BR2_NOTTAKEN( 7, bge, -1,  1)
    TEST_BR2_NOTTAKEN( 8, bge, 0x80000000, 0x7fffffff)
TEST_SUITE_END
