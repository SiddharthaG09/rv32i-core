// lh.S -- rv32ui LH instruction test (signed halfword load via SH store)
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_LD_OP( 2, lh, sh, 0x00000000, 0, 0x00000000)
    TEST_LD_OP( 3, lh, sh, 0x00000abc, 0, 0x00000abc)   // positive half
    TEST_LD_OP( 4, lh, sh, 0xffffffff, 0, 0x0000ffff)   // 0xffff -> sign ext
    TEST_LD_OP( 5, lh, sh, 0xffff8000, 0, 0x00008000)   // 0x8000 -> negative
    TEST_LD_OP( 6, lh, sh, 0x00007fff, 0, 0x00007fff)   // max positive half
    // Upper halfword of a word (offset 2 within the word).
    TEST_LD_OP( 7, lh, sh, 0xffffbeef, 2, 0x0000beef)
TEST_SUITE_END
