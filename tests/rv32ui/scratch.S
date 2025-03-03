// scratch.S -- shared writable scratch area for rv32ui load/store tests.
// Linked alongside each rv32ui test; `test_scratch` is referenced by the
// TEST_LD_OP macro. Kept word-aligned and a few words long.

    .section .data
    .align 4
    .globl test_scratch
test_scratch:
    .zero 64
