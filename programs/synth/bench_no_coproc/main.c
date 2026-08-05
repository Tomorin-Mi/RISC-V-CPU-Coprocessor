// Benchmark Program
//  - Written by z5488646, z5535409 for the UNSW COMP3211 Design Project, 26T2.

// Despite everything, it's still C.

// We finally arrive at the benchmark program! This makes use of structs and a few other fun to debug data structures,
// hence why we do it last.

// NOTE: If you declare any global variables, you must do so either as constants (with const pre-pended) or without initial
// values. If you don't do this, then C will expect that DMEM has been pre-loaded with those values, which is not permitted
// and will be discarded when you load it to the Basys3.

#include <stdint.h>

#define MARK_LEN 5

// The benchmark processes 100 raw student records.
#define NUM_STUDENT_RECORDS 100

// Represent an empty field
#define EMPTY_MARK (-1)

// Max grade
#define MAX_TOTAL 100

// Needs to be present for simulation when we run the benchmarks, as UART
// transmission is incredibly expensive in terms of cycles.
#define DISABLE_UART

// Memory-mapped byte registers for the 16-bit seven-segment value.
#define IO_SEGOUT_LO_ADDR 0x00004001
#define IO_SEGOUT_HI_ADDR 0x00004002

#define IO_UART_TX_ADDR 0x00004007
#define IO_UART_CTRL_ADDR 0x00004007

#define IO_UART_RX_FULL 128
#define IO_UART_RX_EMPTY 64
#define IO_UART_TX_FULL 32
#define IO_UART_TX_EMPTY 16

void printf(const char *format);

void printf(const char *format) {
    volatile uint8_t *uart_ctrl = (volatile uint8_t *)IO_UART_CTRL_ADDR;
    volatile uint8_t *uart_tx = (volatile uint8_t *)IO_UART_TX_ADDR;
    for (int i = 0; format[i] != '\0'; i++) {
        // Stall until the FIFO is empty.
        while (*uart_ctrl & IO_UART_TX_FULL) {
            // Inline ASM clobbering memory. This prevents the compiler from
            // re-ordering that write.
            __asm volatile (
                ""
                :
                :
                : "memory"
            );
        }

        *uart_tx = format[i];
    }
}

typedef struct {
    uint8_t ID;
    int8_t records[MARK_LEN];
} student_t;

_Static_assert(
    sizeof(student_t) == 6,
    "student_t must contain exactly six bytes"
);


typedef struct {
    uint8_t ID;
    uint8_t records[MARK_LEN];
    uint8_t total;
} processed_student_t;

_Static_assert(
    sizeof(processed_student_t) == 7,
    "processed_student_t must contain exactly seven bytes"
);

volatile processed_student_t processed_students[NUM_STUDENT_RECORDS];
volatile uint8_t processed_student_count;
volatile uint16_t benchmark_average;

// Fixed, sorted benchmark dataset containing 100 raw records.
// Negative marks represent empty fields.
const student_t students[] = {
    { .ID = 0x20, .records = { 4,  7, 10, 15, 18} },
    { .ID = 0x21, .records = { 7, 12, 17, 26,  0} },
    { .ID = 0x22, .records = {10, 17, 24,  6, 13} },
    { .ID = 0x23, .records = {13, 22,  0, 17, 26} },
    { .ID = 0x24, .records = {16, 27,  7, 28,  8} },
    { .ID = 0x25, .records = {19,  1, 14,  8, 21} },
    { .ID = 0x26, .records = {22,  6, 21, 19,  3} },
    { .ID = 0x27, .records = {25, 11, 28, EMPTY_MARK, 16} },
    { .ID = 0x28, .records = {28, EMPTY_MARK, 4, 10, 29} },
    { .ID = 0x29, .records = { 0, 21, 11, 21, 11} },
    { .ID = 0x2A, .records = { 3, 26, 18,  1, 24} },
    { .ID = 0x2B, .records = { 6,  0, 25, 12,  6} },
    { .ID = 0x2C, .records = { 9,  5,  1, 23, 19} },
    { .ID = 0x2D, .records = {12, 10,  8,  3,  1} },
    { .ID = 0x2E, .records = {15, 15, 15, 14, 14} },
    { .ID = 0x2F, .records = {18, 20, 22, 25, 27} },

    { .ID = 0x30, .records = {21, 25, 29,  5,  9} },
    { .ID = 0x31, .records = {24, 30,  5, 16, 22} },
    { .ID = 0x32, .records = {27, EMPTY_MARK, 12, 27, 4} },
    { .ID = 0x33, .records = {30,  9, 19,  7, 17} },
    { .ID = 0x34, .records = { 2, 14, 26, EMPTY_MARK, 30} },
    { .ID = 0x35, .records = { 5, 19,  2, 29, 12} },
    { .ID = 0x36, .records = { 8, 24,  9,  9, 25} },
    { .ID = 0x37, .records = {11, 29, 16, 20,  7} },
    { .ID = 0x38, .records = {14,  3, 23,  0, 20} },
    { .ID = 0x39, .records = {17,  8, 30, 11,  2} },
    { .ID = 0x3A, .records = {20, 13,  6, 22, 15} },
    { .ID = 0x3B, .records = {23, 18, 13,  2, 28} },
    { .ID = 0x3C, .records = {26, EMPTY_MARK, 20, 13, 10} },
    { .ID = 0x3D, .records = {29, 28, 27, 24, 23} },
    { .ID = 0x3E, .records = { 1,  2,  3,  4,  5} },
    { .ID = 0x3F, .records = { 4,  7, 10, 15, 18} },

    { .ID = 0x40, .records = { 7, 12, 17, 26,  0} },
    { .ID = 0x41, .records = {10, 17, 24, EMPTY_MARK, 13} },
    { .ID = 0x42, .records = {13, 22,  0, 17, 26} },
    { .ID = 0x43, .records = {16, 27,  7, 28,  8} },
    { .ID = 0x44, .records = {19,  1, 14,  8, 21} },
    { .ID = 0x45, .records = {22,  6, 21, 19,  3} },
    { .ID = 0x46, .records = {25, EMPTY_MARK, 28, 30, 16} },
    { .ID = 0x47, .records = {28, 16,  4, 10, 29} },
    { .ID = 0x48, .records = { 0, 21, 11, 21, 11} },
    { .ID = 0x49, .records = { 3, 26, 18,  1, 24} },
    { .ID = 0x4A, .records = { 6,  0, 25, 12,  6} },
    { .ID = 0x4B, .records = { 9,  5,  1, 23, 19} },
    { .ID = 0x4C, .records = {12, 10,  8,  3,  1} },
    { .ID = 0x4D, .records = {15, 15, 15, 14, 14} },
    { .ID = 0x4E, .records = {18, 20, 22, EMPTY_MARK, 27} },
    { .ID = 0x4F, .records = {21, 25, 29,  5,  9} },

    { .ID = 0x50, .records = {24, EMPTY_MARK, 5, 16, 22} },
    { .ID = 0x51, .records = {27,  4, 12, 27,  4} },
    { .ID = 0x52, .records = {30,  9, 19,  7, 17} },
    { .ID = 0x53, .records = { 2, 14, 26, 18, 30} },
    { .ID = 0x54, .records = { 5, 19,  2, 29, 12} },
    { .ID = 0x55, .records = { 8, 24,  9,  9, 25} },
    { .ID = 0x56, .records = {11, 29, 16, 20,  7} },
    { .ID = 0x57, .records = {14,  3, 23,  0, 20} },
    { .ID = 0x58, .records = {17,  8, 30, 11,  2} },
    { .ID = 0x59, .records = {20, 13,  6, 22, 15} },
    { .ID = 0x5A, .records = {23, EMPTY_MARK, 13, 2, 28} },
    { .ID = 0x5B, .records = {26, 23, 20, EMPTY_MARK, 10} },
    { .ID = 0x5C, .records = {29, 28, 27, 24, 23} },
    { .ID = 0x5D, .records = { 1,  2,  3,  4,  5} },
    { .ID = 0x5E, .records = { 4,  7, 10, 15, 18} },
    { .ID = 0x5F, .records = { 7, 12, 17, 26,  0} },

    { .ID = 0x60, .records = {10, 17, 24,  6, 13} },
    { .ID = 0x61, .records = {13, 22,  0, 17, 26} },
    { .ID = 0x62, .records = {16, 27,  7, 28,  8} },
    { .ID = 0x63, .records = {19,  1, 14,  8, 21} },
    { .ID = 0x64, .records = {22, EMPTY_MARK, 21, 19, 3} },
    { .ID = 0x65, .records = {25, 11, 28, 30, 16} },
    { .ID = 0x66, .records = {28, 16,  4, 10, 29} },
    { .ID = 0x67, .records = { 0, 21, 11, 21, 11} },
    { .ID = 0x68, .records = { 3, 26, 18, EMPTY_MARK, 24} },
    { .ID = 0x69, .records = { 6,  0, 25, 12,  6} },
    { .ID = 0x6A, .records = { 9,  5,  1, 23, 19} },
    { .ID = 0x6B, .records = {12, 10,  8,  3,  1} },
    { .ID = 0x6C, .records = {15, 15, 15, 14, 14} },
    { .ID = 0x6D, .records = {18, 20, 22, 25, 27} },
    { .ID = 0x6E, .records = {21, EMPTY_MARK, 29, 5, 9} },
    { .ID = 0x6F, .records = {24, 30,  5, 16, 22} },

    { .ID = 0x70, .records = {27,  4, 12, 27,  4} },
    { .ID = 0x71, .records = {30,  9, 19,  7, 17} },
    { .ID = 0x72, .records = { 2, 14, 26, 18, 30} },
    { .ID = 0x73, .records = { 5, 19,  2, 29, 12} },
    { .ID = 0x74, .records = { 8, 24,  9,  9, 25} },
    { .ID = 0x75, .records = {11, 29, 16, EMPTY_MARK, 7} },
    { .ID = 0x76, .records = {14,  3, 23,  0, 20} },
    { .ID = 0x77, .records = {17,  8, 30, 11,  2} },
    { .ID = 0x78, .records = {20, EMPTY_MARK, 6, 22, 15} },
    { .ID = 0x79, .records = {23, 18, 13,  2, 28} },
    { .ID = 0x7A, .records = {26, 23, 20, 13, 10} },
    { .ID = 0x7B, .records = {29, 28, 27, 24, 23} },

    // Eight records from the assignment's Table 1.
    { .ID = 0x8A, .records = {15,  8,  9, 20, 45} },
    { .ID = 0x8C, .records = {12,  9,  6, 15, EMPTY_MARK} },
    { .ID = 0x8D, .records = {15, 10, 10, 18, 55} },
    { .ID = 0x8F, .records = {10,  5,  7, 12, 45} },
    { .ID = 0x91, .records = {10, 10,  0,  0,  0} },
    { .ID = 0x91, .records = {10, 10, 11, 15, 40} },
    { .ID = 0x93, .records = {20, 10, 10, 15, 30} },
    { .ID = 0x9C, .records = {10,  5,  6,  5, 25} }
};

_Static_assert(
    sizeof(students) / sizeof(students[0]) == NUM_STUDENT_RECORDS,
    "The raw benchmark dataset must contain exactly 100 records"
);

int main(void) {

    // STEP 1: Copy the raw dataset from IMEM to DMEM and replace
    // every negative mark, which represents an empty field, with zero.

    // Write a canary to the 7-segment display first though so we can see what's going on.
    *(volatile uint16_t *)IO_SEGOUT_LO_ADDR = 0x0001;

    #ifndef DISABLE_UART
    printf("START\r\n");
    #endif

    *(volatile uint16_t *)IO_SEGOUT_LO_ADDR = 0x0008;

    for (int i = 0; i < NUM_STUDENT_RECORDS; i++) {
        processed_students[i].ID = students[i].ID;

        for (int j = 0; j < MARK_LEN; j++) {
            int8_t mark = students[i].records[j];

            if (mark < 0) { // Empty
                processed_students[i].records[j] = 0;
            } else {
                processed_students[i].records[j] = (uint8_t)mark;
            }
        }

        // The total is calculated during STEP 2.
        processed_students[i].total = 0;
    }

    *(volatile uint16_t *)IO_SEGOUT_LO_ADDR = 0x0002;

    // STEP 2: Sum the five marks for each record and cap the total at 100.
    for (int i = 0; i < NUM_STUDENT_RECORDS; i++) {
        uint16_t total = 0;

        for (int j = 0; j < MARK_LEN; j++) {
            total += processed_students[i].records[j];
        }

        if (total > MAX_TOTAL) {
            total = MAX_TOTAL; // Clipping
        }

        processed_students[i].total = (uint8_t)total;
    }

    *(volatile uint16_t *)IO_SEGOUT_LO_ADDR = 0x0003;

    // STEP 3: Remove duplicate IDs.
    //
    // The input records are sorted by ID, so records with the same ID
    // always form one consecutive group. For each group, retain only
    // the record with the highest total mark.
    int read_index = 0;
    int write_index = 0;

    while (read_index < NUM_STUDENT_RECORDS) {
        uint8_t current_ID = processed_students[read_index].ID;
        int best_index = read_index;
        int next_index = read_index + 1;

        // Search the remainder of the current ID group.
        while (next_index < NUM_STUDENT_RECORDS && processed_students[next_index].ID == current_ID) {
            if (processed_students[next_index].total > processed_students[best_index].total) {
                best_index = next_index;
            }
            next_index++;
        }

        if (write_index != best_index) {
            processed_students[write_index] = processed_students[best_index];
        }

        write_index++;
        read_index = next_index;
    }

    // Only the records before processed_student_count are valid.
    processed_student_count = (uint8_t)write_index;

    // Clear entries outside the valid processed dataset so removed
    // records are not left as stale data in DMEM.
    for (int i = write_index; i < NUM_STUDENT_RECORDS; i++) {
        processed_students[i].ID = 0;

        for (int j = 0; j < MARK_LEN; j++) {
            processed_students[i].records[j] = 0;
        }

        processed_students[i].total = 0;
    }

    // STEP 4: Sum the totals of the retained records.
    // The average is calculated in the next step.

    int grand_total = 0;

    for (int i = 0; i < processed_student_count; i++) {
        grand_total += processed_students[i].total;
    }

    // RV32I has no hardware division instruction. Calculate the integer
    // average using repeated subtraction so no external division routine
    // is required during linking.
    uint16_t average = 0;
    uint32_t remainder = (uint32_t)grand_total;

    if (processed_student_count > 0) {
        while (remainder >= processed_student_count) {
            remainder -= processed_student_count;
            average++;
        }
    }

    // Save the final average in DMEM.
    benchmark_average = average;

    // STEP 5: Display the average total mark using memory-mapped I/O.
    //
    // These are volatile pointers because writes to these addresses control
    // hardware and must not be removed or reordered by the compiler.
    volatile uint8_t *const sevenseg_low =
        (volatile uint8_t *)(uintptr_t)IO_SEGOUT_LO_ADDR;

    volatile uint8_t *const sevenseg_high =
        (volatile uint8_t *)(uintptr_t)IO_SEGOUT_HI_ADDR;

    // Write the low byte first and the high byte last.
    *sevenseg_low = (uint8_t)(average & 0xFF);
    *sevenseg_high = (uint8_t)(average >> 8);

    // Write the result to the UART console, if connected.
    #ifndef DISABLE_UART
    printf("DONE\r\n");
    #endif

    // TODO don't do this - this is only to validate that the code works.
    __asm volatile (
        "mv s2, %0\n\t"
        "mv s3, %1\n\t"
        "mv s4, %2\n\t"
        :
        : "r" (average),
        "r" (processed_student_count),
        "r" (grand_total)
        : "s2", "s3", "s4"
    );

    for (;;) {

    }

    return 0;
}