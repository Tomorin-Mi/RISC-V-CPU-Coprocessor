.section .text.start
.global _start
_start:
    /* Use the top of Matt's 128 KiB synthesized DMEM as the stack. */
    lui sp, 0xF0020
    add s0, zero, sp
    jal ra, main

halt:
    jal zero, halt
