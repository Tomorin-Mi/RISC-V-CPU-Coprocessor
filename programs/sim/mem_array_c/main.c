// Read to and write from some values in .rodata and .bss by summing the first 10 digits of Pi.
// If you change this program, ensure you use objdump or otherwise to make sure GCC didn't just
// optimize it to an ADDI with the result to s2.

// We're not running with firmware and too time-constrained to write
// a bootloader and ROM interface, so the only constants we're allowed
// are those that are initialized and constant, or those that are uninitialized
// (i.e., no .data segment, only .bss and .rodata).

// Note as well that this also tests if bus contention is being resolved: If it isn't, then our
// fetch and memory units will attempt to simultaneously drive the instruction memory address line,
// causing it (and consequentially its corresponding data line) to be (others => 'X'), which will
// trip the illegal opcode exception and fail the simulation.

const int src_array[] = {
    1, 4, 1, 5, 9, 2, 6, 5, 3, 5
};

int res;

int main(void) {
    // Assembly will jump to this function.

    res = 0;

    for (int i = 0; i < 10; i++) {
        res += src_array[i];
    }

    __asm volatile (
        "mv s2, %0\n\t"
        :
        : "r" (res)
        : "s2"
    );

    for (;;) {

    }
    // Unreachable.

    return 0;
}