// sll.S -- rv32ui SLL instruction test (shift amount is rs2[4:0])
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_RR_OP( 2, sll, 0x00000001, 0x00000001, 0)
    TEST_RR_OP( 3, sll, 0x00000002, 0x00000001, 1)
    TEST_RR_OP( 4, sll, 0x00000080, 0x00000001, 7)
    TEST_RR_OP( 5, sll, 0x00004000, 0x00000001, 14)
    TEST_RR_OP( 6, sll, 0x80000000, 0x00000001, 31)
    TEST_RR_OP( 7, sll, 0xffffff80, 0xffffffff, 7)
    TEST_RR_OP( 8, sll, 0x80000000, 0xffffffff, 31)
    // Only low 5 bits of shamt are used: shift by 32 == shift by 0.
    TEST_RR_OP( 9, sll, 0x21212121, 0x21212121, 32)
    TEST_RR_OP(10, sll, 0x42424242, 0x21212121, 33)
TEST_SUITE_END
