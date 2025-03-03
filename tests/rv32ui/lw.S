// lw.S -- rv32ui LW instruction test (store with SW, read back with LW)
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_LD_OP( 2, lw, sw, 0x00000000, 0,  0x00000000)
    TEST_LD_OP( 3, lw, sw, 0xffffffff, 4,  0xffffffff)
    TEST_LD_OP( 4, lw, sw, 0x12345678, 8,  0x12345678)
    TEST_LD_OP( 5, lw, sw, 0x80000001, 12, 0x80000001)
    TEST_LD_OP( 6, lw, sw, 0xdeadbeef, 16, 0xdeadbeef)
    // Negative offset addressing.
    TEST_CASE_NUM(7)
    la   t3, test_scratch
    addi t3, t3, 16
    li   t2, 0xcafef00d
    sw   t2, -8(t3)
    lw   t0, -8(t3)
    li   t1, 0xcafef00d
    bne  t0, t1, fail
TEST_SUITE_END
