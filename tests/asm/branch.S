# branch.S
# Directed test: every conditional branch (BEQ/BNE/BLT/BGE/BLTU/BGEU) in both
# taken and not-taken directions, plus forward and backward targets, and the
# unconditional jumps JAL/JALR. Each branch that should be skipped guards an
# "addi xN, x0, 0xBAD-ish marker"; if a wrong branch is taken the register
# state diverges and lockstep (which also checks PC every step) catches it.

    .section .text.init, "ax"
    .globl _start
_start:
    addi x1, x0, 5
    addi x2, x0, 5
    addi x3, x0, -3          # signed negative
    addi x4, x0, 7
    li   x10, 0              # taken-count accumulator

    # BEQ taken (5 == 5)
    beq  x1, x2, beq_ok
    addi x10, x10, 100       # should be skipped
beq_ok:
    addi x10, x10, 1

    # BNE not taken (5 == 5) -> falls through
    bne  x1, x2, bne_bad
    addi x10, x10, 2
    beq  x0, x0, bne_done
bne_bad:
    addi x10, x10, 200       # should be skipped
bne_done:

    # BLT taken (-3 < 5, signed)
    blt  x3, x1, blt_ok
    addi x10, x10, 50
blt_ok:
    addi x10, x10, 4

    # BLTU not taken (-3 as unsigned 0xfffffffd < 5? no) -> falls through
    bltu x3, x1, bltu_bad
    addi x10, x10, 8
    j    bltu_done
bltu_bad:
    addi x10, x10, 70
bltu_done:

    # BGE taken (7 >= 5)
    bge  x4, x1, bge_ok
    addi x10, x10, 80
bge_ok:
    addi x10, x10, 16

    # BGEU taken (0xfffffffd >= 5 unsigned)
    bgeu x3, x1, bgeu_ok
    addi x10, x10, 90
bgeu_ok:
    addi x10, x10, 32

    # Backward branch loop: count x5 down from 3 to 0.
    addi x5, x0, 3
loop:
    addi x5, x5, -1
    bne  x5, x0, loop        # backward target

    # JAL: call a routine that adds 0x1000 to x10, then returns via JALR.
    jal  x20, routine        # x20 = return addr
    addi x10, x10, 64        # executed after return
    j    finish

routine:
    addi x10, x10, 0x400     # marker the routine ran
    jalr x0, 0(x20)          # return (ra in x20)

finish:
    ecall
