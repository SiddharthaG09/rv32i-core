# mem.S
# Directed test: load/store of every width (SB/SH/SW, LB/LH/LW/LBU/LHU) at
# several alignments, exercising the byte-enable and sign/zero-extension paths.
# A small scratch area in .bss is used as the target. Verified in lockstep.

    .section .text.init, "ax"
    .globl _start
_start:
    la   x1, scratch            # base pointer

    # --- word store/load ---
    lui  x2, 0xDEADB            # 0xDEADB000
    addi x2, x2, 0x6EF          # x2 = 0xDEADB6EF (sign-extend ok, bit11=0)
    sw   x2, 0(x1)
    lw   x3, 0(x1)              # x3 == x2

    # --- byte stores at all 4 offsets ---
    addi x4, x0, 0x11
    addi x5, x0, 0x22
    addi x6, x0, 0x33
    addi x7, x0, 0x44
    sb   x4, 4(x1)             # scratch+4 byte0
    sb   x5, 5(x1)             # byte1
    sb   x6, 6(x1)             # byte2
    sb   x7, 7(x1)             # byte3
    lw   x8, 4(x1)            # x8 == 0x44332211

    # --- byte loads, signed and unsigned ---
    addi x9, x0, 0x80
    sb   x9, 8(x1)            # store 0x80
    lb   x10, 8(x1)          # signed -> 0xffffff80
    lbu  x11, 8(x1)          # unsigned -> 0x00000080

    # --- halfword store/load ---
    lui  x12, 0x8            # build 0x8ABC into low half via addi
    addi x12, x12, -0x544    # 0x8000 - 0x544 = 0x7ABC... keep simple below
    addi x13, x0, 0
    lui  x13, 0x0
    addi x13, x0, 0x5A5      # x13 = 0x5A5 (positive half)
    sh   x13, 12(x1)        # store half at +12 (aligned)
    lhu  x14, 12(x1)        # 0x000005A5
    lh   x15, 12(x1)        # sign-extend (bit15=0) -> 0x000005A5

    # signed half with high bit set
    lui  x16, 0xF           # 0xF000
    addi x16, x16, -1       # 0xEFFF -> low half 0xEFFF, bit15=1
    sh   x16, 14(x1)        # +14 (upper half of the word at +12)
    lh   x17, 14(x1)        # sign-extend -> 0xffffefff
    lhu  x18, 14(x1)        # zero-extend -> 0x0000efff

    ecall

    .section .bss
    .align 4
scratch:
    .zero 64
