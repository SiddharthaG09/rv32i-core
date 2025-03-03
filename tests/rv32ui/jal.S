// jal.S -- rv32ui JAL instruction test
//
// Checks that JAL (a) transfers control to its PC-relative target and (b)
// links pc+4 (the address of the following instruction) into rd. The lockstep
// ISS additionally validates the exact PC every step.
#include "test_macros.h"

TEST_SUITE_BEGIN
    // (a) Control transfer: forward jump must skip the trap.
    TEST_CASE_NUM(2)
    jal  t0, 1f
    j    fail              // must be skipped
1:

    // (b) Link value: rd must equal the address of the instruction right after
    // the JAL. Capture that address with a label + AUIPC and compare.
    TEST_CASE_NUM(3)
    jal  t1, 3f           // jump forward; t1 = address of label `after` below
after:
    j    fail             // skipped
3:
    la   t2, after        // t2 = address of the post-JAL instruction
    bne  t1, t2, fail     // link must point there

    // (c) Backward jump also works: bounce back through a small trampoline.
    TEST_CASE_NUM(4)
    j    4f               // forward over the trampoline
back:
    jal  t3, 5f           // backward-reached JAL jumps forward to 5f
    j    fail
4:
    jal  t4, back         // jump backward into the trampoline
5:
TEST_SUITE_END
