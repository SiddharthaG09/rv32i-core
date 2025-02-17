/* link.ld
 * Minimal linker script for the rv32i-core test programs.
 *
 * The core resets with PC = 0, so _start must sit at address 0. Everything
 * (text, rodata, data, bss) is packed into one contiguous image starting at 0;
 * the testbench loads the whole thing into its flat memory. The stack lives at
 * the top of the modeled memory and is set up by crt0.
 *
 * MEM_BYTES below must not exceed the testbench memory size.
 */

OUTPUT_ARCH("riscv")
ENTRY(_start)

MEMORY {
  RAM (rwx) : ORIGIN = 0x00000000, LENGTH = 64K
}

SECTIONS {
  . = 0x00000000;

  .text : {
    *(.text.init)     /* crt0 _start goes first */
    *(.text)
    *(.text.*)
  } > RAM

  .rodata : {
    . = ALIGN(4);
    *(.rodata)
    *(.rodata.*)
    *(.srodata)
    *(.srodata.*)
  } > RAM

  .data : {
    . = ALIGN(4);
    *(.data)
    *(.data.*)
    *(.sdata)
    *(.sdata.*)
  } > RAM

  .bss : {
    . = ALIGN(4);
    _bss_start = .;
    *(.bss)
    *(.bss.*)
    *(.sbss)
    *(.sbss.*)
    *(COMMON)
    . = ALIGN(4);
    _bss_end = .;
  } > RAM

  . = ALIGN(4);
  _end = .;

  /* Top-of-memory stack pointer for crt0. */
  _stack_top = ORIGIN(RAM) + LENGTH(RAM);

  /DISCARD/ : {
    *(.comment)
    *(.note.*)
    *(.riscv.attributes)
    *(.eh_frame)
  }
}
