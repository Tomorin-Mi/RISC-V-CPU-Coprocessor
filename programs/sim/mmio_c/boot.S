# All we have to do here is just set up the stack pointer.
# C can handle the rest.

.section .text
.global _start
_start:
    lui sp, 0xF0003
    add s0, zero, sp
    j main
