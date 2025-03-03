// andi.S -- rv32ui ANDI instruction test
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_IMM_OP( 2, andi, 0x00000000, 0xff00ff00, 0x0f0)
    TEST_IMM_OP( 3, andi, 0x000000f0, 0x0ff00ff0, 0x0f0)
    TEST_IMM_OP( 4, andi, 0x0000000f, 0x00ff00ff, 0x70f)
    TEST_IMM_OP( 5, andi, 0x00000000, 0xf00ff00f, 0x0f0)
    // Negative immediate is sign-extended to 0xffffffff... so masks high bits.
    TEST_IMM_OP( 6, andi, 0xff00ff00, 0xff00ff00, -1)
    TEST_IMM_OP( 7, andi, 0x12345670, 0x12345678, -16)
TEST_SUITE_END
