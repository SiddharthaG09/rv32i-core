// sra.S -- rv32ui SRA instruction test (arithmetic right shift, shamt rs2[4:0])
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_RR_OP( 2, sra, 0x80000000, 0x80000000, 0)
    TEST_RR_OP( 3, sra, 0xc0000000, 0x80000000, 1)
    TEST_RR_OP( 4, sra, 0xff000000, 0x80000000, 7)
    TEST_RR_OP( 5, sra, 0xfffe0000, 0x80000000, 14)
    TEST_RR_OP( 6, sra, 0xffffffff, 0x80000000, 31)
    // Positive value: SRA == SRL.
    TEST_RR_OP( 7, sra, 0x00ffffff, 0x7fffffff, 7)
    TEST_RR_OP( 8, sra, 0x00000000, 0x7fffffff, 31)
    // Negative value sign-fills.
    TEST_RR_OP( 9, sra, 0xffffffff, 0xffffffff, 7)
    // shamt masked to low 5 bits (shift by 32 == 0).
    TEST_RR_OP(10, sra, 0x81818181, 0x81818181, 32)
TEST_SUITE_END
