// lb.S -- rv32ui LB instruction test (signed byte load via SB store)
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_LD_OP( 2, lb, sb, 0x00000000, 0, 0x00000000)
    TEST_LD_OP( 3, lb, sb, 0x0000007f, 0, 0x0000007f)   // max positive byte
    TEST_LD_OP( 4, lb, sb, 0xffffff80, 0, 0x00000080)   // 0x80 -> negative
    TEST_LD_OP( 5, lb, sb, 0xffffffff, 0, 0x000000ff)   // 0xff -> -1
    // Each byte lane within a word.
    TEST_LD_OP( 6, lb, sb, 0xffffffaa, 1, 0x000000aa)
    TEST_LD_OP( 7, lb, sb, 0x00000055, 2, 0x00000055)
    TEST_LD_OP( 8, lb, sb, 0xffffff80, 3, 0x00000080)
TEST_SUITE_END
