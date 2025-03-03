// xori.S -- rv32ui XORI instruction test
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_IMM_OP( 2, xori, 0xff00ffff, 0xff00ff00, 0x0ff)
    TEST_IMM_OP( 3, xori, 0x0ff00f0f, 0x0ff00ff0, 0x0ff)
    TEST_IMM_OP( 4, xori, 0x00ff07f0, 0x00ff00ff, 0x70f)
    // XOR with sign-extended -1 inverts all bits.
    TEST_IMM_OP( 5, xori, 0x00ff00ff, 0xff00ff00, -1)
    TEST_IMM_OP( 6, xori, 0xedcba987, 0x12345678, -1)
TEST_SUITE_END
