// lhu.S -- rv32ui LHU instruction test (unsigned halfword load)
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_LD_OP( 2, lhu, sh, 0x00000000, 0, 0x00000000)
    TEST_LD_OP( 3, lhu, sh, 0x00000abc, 0, 0x00000abc)
    TEST_LD_OP( 4, lhu, sh, 0x0000ffff, 0, 0x0000ffff)   // zero-extended
    TEST_LD_OP( 5, lhu, sh, 0x00008000, 0, 0x00008000)   // no sign extension
    TEST_LD_OP( 6, lhu, sh, 0x00007fff, 0, 0x00007fff)
    TEST_LD_OP( 7, lhu, sh, 0x0000beef, 2, 0x0000beef)   // upper half
TEST_SUITE_END
