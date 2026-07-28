# Fibonacci time!

.section .text
.global _start
_start:
    j entrypoint
fib:
    addi t0, zero, 1
    addi t1, zero, 0
fib_loop:
    addi t2, t0, 0
    add t0, t0, t1
    addi t1, t2, 0
    addi a0, a0, -1
    blt zero, a0, fib_loop
    addi a0, t0, 0
    jr ra
entrypoint:
    addi a0, zero, 5
    jal ra, fib
    addi s2, a0, 0
    addi a0, zero, 10
    jal ra, fib
    addi s3, a0, 0
    addi a0, zero, 32
    jal ra, fib
    addi s4, a0, 0
end:
    j end
