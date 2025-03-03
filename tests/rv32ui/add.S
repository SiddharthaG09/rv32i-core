// add.S -- rv32ui ADD instruction test
#include "test_macros.h"

TEST_SUITE_BEGIN

    // Basic arithmetic.
    TEST_RR_OP( 2, add, 0x00000000, 0x00000000, 0x00000000)
    TEST_RR_OP( 3, add, 0x00000002, 0x00000001, 0x00000001)
    TEST_RR_OP( 4, add, 0x0000000a, 0x00000003, 0x00000007)

    // Signed/overflow wraparound (two's complement, no trap).
    TEST_RR_OP( 5, add, 0xffffffff, 0x00000000, 0xffffffff)
    TEST_RR_OP( 6, add, 0xfffffffe, 0xffffffff, 0xffffffff)
    TEST_RR_OP( 7, add, 0x80000000, 0x00000001, 0x7fffffff)
    TEST_RR_OP( 8, add, 0x7fffffff, 0xffffffff, 0x80000000)
    TEST_RR_OP( 9, add, 0x00000000, 0x80000000, 0x80000000)

    // Carry across the word.
    TEST_RR_OP(10, add, 0x00000000, 0xffffffff, 0x00000001)

TEST_SUITE_END
