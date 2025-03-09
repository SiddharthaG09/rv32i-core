# jalr_target.S
# Hazard test: JALR target computation + flush, including the case where the
# JALR base register is produced by an immediately preceding instruction (so the
# target depends on a forwarded value). JALR resolves in EX and flushes the two
# younger instructions; an incorrect target or missing forward sends control to
# the wrong place and diverges from the ISS.

    .section .text.init, "ax"
    .globl _start
_start:
    li   x10, 0

    # JALR to a register-computed target; shadow instructions must be flushed.
    la   x1, target_a
    jalr x5, 0(x1)
    addi x10, x10, 0x100     # shadow -- skipped
    addi x10, x10, 0x200     # shadow -- skipped
target_a:
    addi x10, x10, 1

    # JALR base produced by the IMMEDIATELY preceding instruction (forward into
    # the JALR target add). la expands to auipc+addi; the addi result must be
    # forwarded to the jalr in EX.
    la   x2, target_b        # x2 computed just before use
    jalr x6, 0(x2)
    addi x10, x10, 0x400     # skipped
target_b:
    addi x10, x10, 2

    # Non-zero immediate offset on JALR.
    la   x3, target_c
    addi x3, x3, -8          # point 8 bytes early
    jalr x0, 8(x3)           # +8 lands exactly on target_c
    addi x10, x10, 0x500     # skipped
target_c:
    addi x10, x10, 4

    # JALR return-address linking: a tiny call/return.
    jal  x20, routine
    addi x10, x10, 16        # runs after return
    j    done

routine:
    addi x10, x10, 8
    jalr x0, 0(x20)          # return via link register

done:
    # Expected a0 = 1 + 2 + 4 + 8 + 16 = 31 (0x1f)
    ecall
