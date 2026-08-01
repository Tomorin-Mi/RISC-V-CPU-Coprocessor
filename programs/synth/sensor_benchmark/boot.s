.section .text.start
.global _start
_start:
    /* Stack near the top of the proposed 1 KiB DMEM window. */
    lui sp, 0xC0000
    addi sp, sp, 1008
    add s0, zero, sp
    jal ra, main

halt:
    jal zero, halt
    