// sw.S -- rv32ui SW instruction test (full-word store, read back with LW)
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_LD_OP( 2, lw, sw, 0x00112233, 0,  0x00112233)
    TEST_LD_OP( 3, lw, sw, 0xffffffff, 4,  0xffffffff)
    TEST_LD_OP( 4, lw, sw, 0x80000000, 8,  0x80000000)
    TEST_LD_OP( 5, lw, sw, 0xa5a5a5a5, 12, 0xa5a5a5a5)
    // Positive and negative offsets to the same cell agree.
    TEST_CASE_NUM(6)
    la   t3, test_scratch
    li   t2, 0x0badf00d
    sw   t2, 20(t3)
    addi t4, t3, 24
    lw   t0, -4(t4)        // same address as 20(t3)
    li   t1, 0x0badf00d
    bne  t0, t1, fail
TEST_SUITE_END
