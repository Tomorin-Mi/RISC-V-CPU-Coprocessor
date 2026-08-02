// Read from and write to some MMIO registers. While we can't test the UART ones,
// we can test the switches and LEDs.
#include <stdint.h>

volatile uint16_t * const SW = (uint16_t * const)0x00004005;
volatile uint16_t * const LED = (uint16_t * const)0x00004003;

int main(void) {
    // Assembly will jump to this function.

    uint16_t sw_vals = *SW;
    *LED = 0x1234;

    __asm volatile (
        "mv s2, %0\n\t"
        :
        : "r" (sw_vals)
        : "s2"
    );

    for (;;) {

    }
    // Unreachable.

    return 0;
}