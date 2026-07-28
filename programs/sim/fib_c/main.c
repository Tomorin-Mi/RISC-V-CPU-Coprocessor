// Finally, C!
//
// This is a C-based re-creation of the fibonnaci test. It does
// this iteratively or recursively, depending on which option
// is enabled.

int fib(int n) {
    int a = 1;
    int b = 0;
    
    for (int i = 0; i < n; i++) {
        int c = a;
        a = a + b;
        b = c;
    }

    return a;
}

int main(void) {
    // Assembly will jump to this function.

    int result_1 = fib(5);
    int result_2 = fib(10);
    int result_3 = fib(32);

    // Since we need these in defined locations, we'll HCF via inline assembly.

    __asm volatile (
        "mv s2, %0\n\t"
        "mv s3, %1\n\t"
        "mv s4, %2\n\t"
        :
        : "r" (result_1), "r" (result_2), "r" (result_3)
        : "s2", "s3", "s4"
    );

    for (;;) {

    }
    // Unreachable.

    return 0;
}