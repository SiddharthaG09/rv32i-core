// ori.S -- rv32ui ORI instruction test
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_IMM_OP( 2, ori, 0xff00ffff, 0xff00ff00, 0x0ff)
    TEST_IMM_OP( 3, ori, 0x0ff00ff0, 0x0ff00ff0, 0x000)
    TEST_IMM_OP( 4, ori, 0x00ff07ff, 0x00ff00ff, 0x70f)
    // Negative immediate sets the high bits via sign extension.
    TEST_IMM_OP( 5, ori, 0xffffffff, 0x00000000, -1)
    TEST_IMM_OP( 6, ori, 0xfffffff0, 0x12345670, -16)
TEST_SUITE_END
