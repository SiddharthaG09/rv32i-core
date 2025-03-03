// srli.S -- rv32ui SRLI instruction test (logical shift-right immediate)
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_IMM_OP( 2, srli, 0x80000000, 0x80000000, 0)
    TEST_IMM_OP( 3, srli, 0x40000000, 0x80000000, 1)
    TEST_IMM_OP( 4, srli, 0x01000000, 0x80000000, 7)
    TEST_IMM_OP( 5, srli, 0x00020000, 0x80000000, 14)
    TEST_IMM_OP( 6, srli, 0x00000001, 0x80000000, 31)
    TEST_IMM_OP( 7, srli, 0x01ffffff, 0xffffffff, 7)
    TEST_IMM_OP( 8, srli, 0x00000001, 0xffffffff, 31)
TEST_SUITE_END
