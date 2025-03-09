# raw_forward.S
# Hazard test: read-after-write dependencies that must be satisfied by EX-stage
# forwarding (EX/MEM->EX and MEM/WB->EX), NOT by the regfile alone. Each
# producer's result is consumed 1 and 2 instructions later, hitting both
# forwarding distances. Lockstep vs the ISS catches any stale operand.

    .section .text.init, "ax"
    .globl _start
_start:
    # Distance-1 forward (EX/MEM -> EX): consumer immediately after producer.
    addi x1, x0, 10
    addi x2, x1, 5          # uses x1 one cycle later -> EX/MEM forward; x2=15

    # Distance-2 forward (MEM/WB -> EX): one independent instr in between.
    addi x3, x0, 100
    addi x4, x0, 7          # filler (independent)
    add  x5, x3, x4         # x3 is 2 ahead -> MEM/WB forward; x5=107

    # Chain where every instruction depends on the previous (all distance-1).
    addi x10, x0, 1
    add  x10, x10, x10      # 2
    add  x10, x10, x10      # 4
    add  x10, x10, x10      # 8
    add  x10, x10, x10      # 16
    add  x10, x10, x10      # 32

    # Forward into both operands simultaneously.
    addi x6, x0, 3
    add  x7, x6, x6         # both rs1 and rs2 forwarded from same producer; 6

    # Producer feeds rs2 (not rs1) of the next op.
    addi x8, x0, 50
    sub  x9, x0, x8         # x9 = -50, x8 forwarded as rs2

    ecall
