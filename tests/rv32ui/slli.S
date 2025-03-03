// slli.S -- rv32ui SLLI instruction test (shift-left immediate, shamt[4:0])
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_IMM_OP( 2, slli, 0x00000001, 0x00000001, 0)
    TEST_IMM_OP( 3, slli, 0x00000002, 0x00000001, 1)
    TEST_IMM_OP( 4, slli, 0x00000080, 0x00000001, 7)
    TEST_IMM_OP( 5, slli, 0x00004000, 0x00000001, 14)
    TEST_IMM_OP( 6, slli, 0x80000000, 0x00000001, 31)
    TEST_IMM_OP( 7, slli, 0xffffff80, 0xffffffff, 7)
    TEST_IMM_OP( 8, slli, 0x80000000, 0xffffffff, 31)
    TEST_IMM_OP( 9, slli, 0x21212121, 0x21212121, 0)
TEST_SUITE_END
