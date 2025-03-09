# load_use.S
# Hazard test: load-use. A load's result is not available until after the MEM
# stage, so an instruction that consumes it in the very next slot cannot be
# satisfied by forwarding -- the pipeline must insert a one-cycle stall (bubble
# in EX) and then forward MEM/WB->EX. Lockstep vs the ISS validates the value.

    .section .text.init, "ax"
    .globl _start
_start:
    la   x1, data            # base pointer

    # Classic load-use: lw then immediate use of the loaded register.
    lw   x2, 0(x1)
    addi x3, x2, 1           # depends on x2 -> must stall one cycle; x3=data0+1

    # Load feeding rs2 of the next instruction.
    lw   x4, 4(x1)
    sub  x5, x0, x4          # x5 = -data1, needs stall

    # Load feeding a branch condition (resolved in EX) -> stall then forward.
    lw   x6, 8(x1)
    addi x7, x0, 0xAB
    beq  x6, x7, hit         # data2 == 0xAB ? (it is) -> taken
    addi x8, x0, 999         # skipped if branch correct
hit:
    addi x8, x8, 1

    # Load then use TWO instructions later: forwarding suffices, no stall.
    lw   x9, 12(x1)
    addi x10, x0, 0          # filler (independent)
    add  x11, x9, x9         # MEM/WB forward; 2*data3

    # Load-use where the consumer is itself a load address computation.
    lw   x12, 16(x1)         # x12 = offset (8)
    add  x13, x1, x12        # address = base + 8, needs stall
    lw   x14, 0(x13)         # loads data2 (0xAB)

    ecall

    .section .data
    .align 4
data:
    .word 0x11111111        # data0
    .word 0x22222222        # data1
    .word 0x000000AB        # data2
    .word 0x33333333        # data3
    .word 8                 # data4 (offset)
