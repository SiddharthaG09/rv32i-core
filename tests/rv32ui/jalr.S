// jalr.S -- rv32ui JALR instruction test
//
// Checks JALR computes target = (rs1 + imm) & ~1, clears the LSB, and links
// pc+4 into rd. The lockstep ISS validates the exact PC each step too.
#include "test_macros.h"

TEST_SUITE_BEGIN
    // (a) Indirect jump to a computed target.
    TEST_CASE_NUM(2)
    la   t0, 1f
    jalr t1, 0(t0)        // jump to 1f; t1 = address after this JALR
    j    fail             // skipped
1:

    // (b) LSB of the target is cleared: jump to (addr | 1) still lands on addr.
    TEST_CASE_NUM(3)
    la   t0, 2f
    ori  t0, t0, 1        // set the low bit
    jalr t2, 0(t0)        // (t0 & ~1) == 2f
    j    fail
2:

    // (c) Non-zero immediate offset.
    TEST_CASE_NUM(4)
    la   t0, 3f
    addi t0, t0, -4       // point 4 bytes before 3f
    jalr t3, 4(t0)        // +4 brings it back to 3f
    j    fail
3:

    // (d) Link value points just past the JALR.
    TEST_CASE_NUM(5)
    la   t0, 4f
    jalr t4, 0(t0)
post:
    j    fail
4:
    la   t5, post
    bne  t4, t5, fail
TEST_SUITE_END
