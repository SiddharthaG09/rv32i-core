# branch_flush.S
# Hazard test: control flow. Branches resolve in EX under predict-not-taken, so
# a TAKEN branch must flush the two younger instructions already in IF/ID. The
# instructions in the shadow of a taken branch are traps; if the flush fails
# they execute and corrupt state, diverging from the ISS (which never runs them)
# and the self-check accumulator. Lockstep also checks PC every step.

    .section .text.init, "ax"
    .globl _start
_start:
    li   x10, 0              # accumulator (a0)
    addi x1, x0, 5
    addi x2, x0, 5

    # Taken branch: the two delay-shadow instructions MUST be flushed.
    beq  x1, x2, t1
    addi x10, x10, 0x100     # shadow 1 -- must not execute
    addi x10, x10, 0x200     # shadow 2 -- must not execute
t1:
    addi x10, x10, 1         # +1

    # Not-taken branch: the following instructions SHOULD execute normally
    # (predict-not-taken is correct, no flush).
    bne  x1, x2, t2          # not taken
    addi x10, x10, 2         # executes -> +2
    addi x10, x10, 4         # executes -> +4
t2:
    addi x10, x10, 8         # +8

    # Back-to-back taken branches: flush, then immediately another taken branch.
    beq  x1, x2, t3
    addi x10, x10, 0x400     # shadow -- skipped
t3:
    beq  x2, x1, t4
    addi x10, x10, 0x500     # shadow -- skipped
t4:
    addi x10, x10, 16        # +16

    # Taken branch immediately followed by a producer/consumer pair at target,
    # exercising flush + forwarding interaction.
    blt  x0, x1, t5          # 0 < 5 -> taken
    addi x10, x10, 0x600     # skipped
t5:
    addi x3, x0, 32
    add  x10, x10, x3        # +32 (forwarded x3)

    # Expected a0 = 1 + 2 + 4 + 8 + 16 + 32 = 63 (0x3f)
    ecall
