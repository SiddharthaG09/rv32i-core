// beq.S -- rv32ui BEQ instruction test (taken and not-taken)
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_BR2_TAKEN(    2, beq,  0,  0)
    TEST_BR2_TAKEN(    3, beq,  1,  1)
    TEST_BR2_TAKEN(    4, beq, -1, -1)
    TEST_BR2_NOTTAKEN( 5, beq,  0,  1)
    TEST_BR2_NOTTAKEN( 6, beq,  1,  0)
    TEST_BR2_NOTTAKEN( 7, beq, -1,  1)
TEST_SUITE_END
