// sb.S -- rv32ui SB instruction test
//
// Verifies SB writes exactly one byte to the addressed lane. Pre-fill a word
// with 0x00000000, store individual bytes at each lane, then LW the word.
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_CASE_NUM(2)
    la   t3, test_scratch
    li   t2, 0x00000000
    sw   t2, 0(t3)
    li   t2, 0xaa
    sb   t2, 0(t3)         // lane 0
    li   t2, 0xbb
    sb   t2, 1(t3)         // lane 1
    li   t2, 0xcc
    sb   t2, 2(t3)         // lane 2
    li   t2, 0xdd
    sb   t2, 3(t3)         // lane 3
    lw   t0, 0(t3)
    li   t1, 0xddccbbaa
    bne  t0, t1, fail

    // Overwrite a single lane and confirm only it changes.
    TEST_CASE_NUM(3)
    li   t2, 0x11
    sb   t2, 2(t3)         // change lane 2 cc->11
    lw   t0, 0(t3)
    li   t1, 0xdd11bbaa
    bne  t0, t1, fail

    // Each lane read back as an unsigned byte.
    TEST_CASE_NUM(4)
    lbu  t0, 3(t3)
    li   t1, 0xdd
    bne  t0, t1, fail
TEST_SUITE_END
