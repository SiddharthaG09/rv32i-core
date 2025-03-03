// lbu.S -- rv32ui LBU instruction test (unsigned byte load)
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_LD_OP( 2, lbu, sb, 0x00000000, 0, 0x00000000)
    TEST_LD_OP( 3, lbu, sb, 0x0000007f, 0, 0x0000007f)
    TEST_LD_OP( 4, lbu, sb, 0x00000080, 0, 0x00000080)   // zero-extended
    TEST_LD_OP( 5, lbu, sb, 0x000000ff, 0, 0x000000ff)
    TEST_LD_OP( 6, lbu, sb, 0x000000aa, 1, 0x000000aa)
    TEST_LD_OP( 7, lbu, sb, 0x00000055, 2, 0x00000055)
    TEST_LD_OP( 8, lbu, sb, 0x000000c3, 3, 0x000000c3)
TEST_SUITE_END
