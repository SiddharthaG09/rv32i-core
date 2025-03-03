// bne.S -- rv32ui BNE instruction test
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_BR2_TAKEN(    2, bne,  0,  1)
    TEST_BR2_TAKEN(    3, bne,  1,  0)
    TEST_BR2_TAKEN(    4, bne, -1,  1)
    TEST_BR2_NOTTAKEN( 5, bne,  0,  0)
    TEST_BR2_NOTTAKEN( 6, bne,  1,  1)
    TEST_BR2_NOTTAKEN( 7, bne, -1, -1)
TEST_SUITE_END
