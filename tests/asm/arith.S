# arith.S
# Directed test: register-immediate and register-register ALU ops plus LUI/
# AUIPC. Pure assembly, no C runtime. Ends in ECALL so the testbench halts.
# Correctness is verified instruction-by-instruction against the ISS in
# lockstep; the final register state is incidental but kept meaningful.

    .section .text.init, "ax"
    .globl _start
_start:
    # --- arithmetic immediates ---
    addi x1, x0, 100        # x1 = 100
    addi x2, x0, -7         # x2 = -7 (0xfffffff9)
    add  x3, x1, x2         # x3 = 93
    sub  x4, x1, x2         # x4 = 107
    xori x5, x1, 0x0f       # x5 = 100 ^ 0x0f
    ori  x6, x0, 0x123      # x6 = 0x123
    andi x7, x1, 0x3c       # x7 = 100 & 0x3c

    # --- shifts ---
    addi x8, x0, 1
    slli x9,  x8, 20        # x9 = 0x100000
    srli x10, x9, 4         # x10 = 0x10000
    addi x11, x0, -16       # 0xfffffff0
    srai x12, x11, 2        # arithmetic >> -> 0xfffffffc

    # --- set-less-than ---
    slti  x13, x2, 0        # (-7 < 0) -> 1
    sltiu x14, x2, 1        # (0xfffffff9 < 1) unsigned -> 0
    slt   x15, x2, x1       # (-7 < 100) -> 1
    sltu  x16, x1, x2       # (100 < 0xfffffff9) unsigned -> 1

    # --- upper immediates ---
    lui   x17, 0xABCDE      # x17 = 0xABCDE000
    auipc x18, 0x10         # x18 = pc + 0x10000

    # --- reg-reg logical ---
    xor   x19, x17, x1
    or    x20, x17, x7
    and   x21, x17, x9
    sll   x22, x8, x1       # shift by x1[4:0]=4 -> 0x10
    srl   x23, x17, x8      # 0xABCDE000 >> 1
    sra   x24, x11, x8      # 0xfffffff0 >>> 1

    ecall                   # halt
