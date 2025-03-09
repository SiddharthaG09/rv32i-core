# back_to_back_deps.S
# Hazard test: long chains of back-to-back dependent instructions, mixing ALU,
# loads, and stores so that forwarding and the load-use stall interact under
# maximum pressure (every instruction depends on its immediate predecessor).
# Lockstep vs the ISS validates the final and intermediate architectural state.

    .section .text.init, "ax"
    .globl _start
_start:
    la   x1, scratch

    # Pure ALU dependency chain (all distance-1 forwards).
    addi x2, x0, 1
    add  x2, x2, x2          # 2
    add  x2, x2, x2          # 4
    slli x2, x2, 2           # 16
    addi x2, x2, -1          # 15
    xori x2, x2, 0xff        # 15 ^ 0xff = 0xf0
    sub  x2, x2, x2          # 0
    ori  x2, x2, 0x5a        # 0x5a

    # Store the chain result, then load it straight back (store->load through
    # memory) and continue the dependency chain on the loaded value.
    sw   x2, 0(x1)
    lw   x3, 0(x1)           # x3 = 0x5a
    addi x4, x3, 1           # load-use stall; 0x5b
    add  x5, x4, x3          # forward x4 and x3; 0x5b + 0x5a = 0xB5

    # Alternating load/compute chain: each load feeds the next address+value.
    sw   x5, 4(x1)
    lw   x6, 4(x1)           # 0xB5
    add  x7, x6, x6          # 0x16A
    sw   x7, 8(x1)
    lw   x8, 8(x1)           # 0x16A
    sub  x9, x8, x6          # 0x16A - 0xB5 = 0xB5

    # Producer feeding a store's DATA operand right after it is produced (rs2
    # forward into MEM via EX).
    addi x11, x0, 0x77
    sw   x11, 12(x1)         # store the just-produced value
    lw   x12, 12(x1)         # read it back -> 0x77

    # Producer feeding a store's ADDRESS base right after production.
    addi x13, x1, 16         # address = scratch+16
    sw   x12, 0(x13)         # uses x13 base (forwarded) and x12 data
    lw   x14, 16(x1)         # 0x77

    ecall

    .section .bss
    .align 4
scratch:
    .zero 64
