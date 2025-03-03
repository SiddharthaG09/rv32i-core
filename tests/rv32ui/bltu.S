// bltu.S -- rv32ui BLTU instruction test (unsigned less-than)
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_BR2_TAKEN(    2, bltu, 0x00000000, 0x00000001)
    TEST_BR2_TAKEN(    3, bltu, 0x00000001, 0xffffffff)   // 1 < big unsigned
    TEST_BR2_TAKEN(    4, bltu, 0x7fffffff, 0x80000000)
    TEST_BR2_NOTTAKEN( 5, bltu, 0x00000001, 0x00000000)
    TEST_BR2_NOTTAKEN( 6, bltu, 0xffffffff, 0x00000001)   // big >= 1
    TEST_BR2_NOTTAKEN( 7, bltu, 0x80000000, 0x7fffffff)
    TEST_BR2_NOTTAKEN( 8, bltu, 0x00000001, 0x00000001)   // equal
TEST_SUITE_END
