# crt0.S
# Startup stub for rv32i-core test programs. Placed at address 0 (.text.init),
# it sets up the stack and bss, calls main(), then halts the simulation with
# ECALL. The exit convention used by the C test harness is:
#
#   a0 (x10) = exit/result code at the moment ECALL executes.
#
# The lockstep testbench treats ECALL/EBREAK as "halt"; for pass/fail programs
# the harness reads a0 (and/or the tohost word) after halt. Pure asm tests that
# just need lockstep-vs-ISS may ignore a0.

    .section .text.init, "ax"
    .globl _start
_start:
    # Initialize stack pointer to top of modeled memory.
    la   sp, _stack_top

    # Zero the .bss section: for (p = _bss_start; p < _bss_end; p++) *p = 0;
    la   t0, _bss_start
    la   t1, _bss_end
1:
    bgeu t0, t1, 2f
    sw   zero, 0(t0)
    addi t0, t0, 4
    j    1b
2:
    # Set gp (global pointer) is unnecessary without __global_pointer$; skip.

    # Call main(); its return value lands in a0 and becomes the exit code.
    call main

    # Fall through to exit with main's return value already in a0.
    .globl _exit
_exit:
    ecall                 # halt the simulation (no CSRs in scope)
3:
    j 3b                  # safety: spin if execution somehow continues
