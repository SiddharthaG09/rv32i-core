// auipc.S -- rv32ui AUIPC instruction test
//
// AUIPC's result is pc + (imm << 12); its absolute value depends on the link
// address, which the lockstep ISS already checks exactly. Here we self-check
// the architectural *relationships* that must hold regardless of load address:
//   - two AUIPC with the same imm at addresses 4 apart differ by exactly 4;
//   - AUIPC x, 0 yields the instruction's own PC, which equals (label) when
//     captured via a nearby reference.
#include "test_macros.h"

TEST_SUITE_BEGIN
    // Relationship: consecutive AUIPCs differ by their PC delta (4).
    TEST_CASE_NUM(2)
1:  auipc t0, 0            // t0 = pc(1)
    auipc t1, 0            // t1 = pc(1)+4
    sub   t2, t1, t0
    li    t3, 4
    bne   t2, t3, fail

    // imm scaling: AUIPC with imm=1 adds 0x1000 relative to imm=0 at same-delta.
    TEST_CASE_NUM(3)
2:  auipc t0, 0            // base
    auipc t1, 1            // pc+4 + 0x1000
    sub   t2, t1, t0       // = 4 + 0x1000
    li    t3, 0x1004
    bne   t2, t3, fail

    // AUIPC x,0 captured against a PC-relative label via `la`-style compare:
    // jal to grab the address of label 3, AUIPC at 3 must equal it.
    TEST_CASE_NUM(4)
    jal   t4, 3f           // t4 = address of the instruction after jal = &3f
3:  auipc t0, 0            // t0 = pc(3f) = t4
    bne   t0, t4, fail
TEST_SUITE_END
