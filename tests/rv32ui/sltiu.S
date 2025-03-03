// sltiu.S -- rv32ui SLTIU instruction test (unsigned compare, imm sign-extended)
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_IMM_OP( 2, sltiu, 0, 0x00000000, 0x000)
    TEST_IMM_OP( 3, sltiu, 1, 0x00000000, 0x001)
    TEST_IMM_OP( 4, sltiu, 0, 0x00000001, 0x000)
    // imm -1 sign-extends to 0xffffffff: almost everything is < it unsigned.
    TEST_IMM_OP( 5, sltiu, 1, 0x00000000, -1)
    TEST_IMM_OP( 6, sltiu, 0, 0xffffffff, -1)     // equal -> 0
    TEST_IMM_OP( 7, sltiu, 0, 0x80000000, 0x7ff)  // big >= small unsigned
    TEST_IMM_OP( 8, sltiu, 1, 0x00000000, 0x001)
TEST_SUITE_END
