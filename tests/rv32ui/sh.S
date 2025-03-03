// sh.S -- rv32ui SH instruction test
//
// Verifies SH writes exactly two bytes and leaves the rest of the word alone.
// Pre-fill a word with 0xffffffff, store a halfword, then LW the whole word.
#include "test_macros.h"

TEST_SUITE_BEGIN
    // Lower halfword: word becomes 0xffff_abcd.
    TEST_CASE_NUM(2)
    la   t3, test_scratch
    li   t2, 0xffffffff
    sw   t2, 0(t3)
    li   t2, 0xabcd
    sh   t2, 0(t3)
    lw   t0, 0(t3)
    li   t1, 0xffffabcd
    bne  t0, t1, fail

    // Upper halfword: word becomes 0x1234_ffff.
    TEST_CASE_NUM(3)
    li   t2, 0xffffffff
    sw   t2, 4(t3)
    li   t2, 0x1234
    sh   t2, 6(t3)         // offset 2 within the word at +4
    lw   t0, 4(t3)
    li   t1, 0x1234ffff
    bne  t0, t1, fail

    // Read back each half independently as zero-extended halfwords.
    TEST_CASE_NUM(4)
    lhu  t0, 4(t3)
    li   t1, 0x0000ffff
    bne  t0, t1, fail
    TEST_CASE_NUM(5)
    lhu  t0, 6(t3)
    li   t1, 0x00001234
    bne  t0, t1, fail
TEST_SUITE_END
