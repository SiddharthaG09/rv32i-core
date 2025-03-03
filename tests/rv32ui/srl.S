// srl.S -- rv32ui SRL instruction test (logical right shift, shamt rs2[4:0])
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_RR_OP( 2, srl, 0x80000000, 0x80000000, 0)
    TEST_RR_OP( 3, srl, 0x40000000, 0x80000000, 1)
    TEST_RR_OP( 4, srl, 0x01000000, 0x80000000, 7)
    TEST_RR_OP( 5, srl, 0x00020000, 0x80000000, 14)
    TEST_RR_OP( 6, srl, 0x00000001, 0x80000000, 31)
    TEST_RR_OP( 7, srl, 0x01ffffff, 0xffffffff, 7)
    TEST_RR_OP( 8, srl, 0x00000001, 0xffffffff, 31)
    // shamt masked to low 5 bits.
    TEST_RR_OP( 9, srl, 0x21212121, 0x21212121, 32)
    TEST_RR_OP(10, srl, 0x10909090, 0x21212121, 33)
TEST_SUITE_END
