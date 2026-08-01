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

// Temporarily use the eight records from Table 1.
#define NUM_STUDENT_RECORDS 8

// Represent an empty field
#define EMPTY_MARK (-1)

// Max grade
#define MAX_TOTAL 100

// Memory-mapped byte registers for the 16-bit seven-segment value.
#define IO_SEGOUT_LO_ADDR 0x00004001
#define IO_SEGOUT_HI_ADDR 0x00004002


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

// Raw dataset from Table 1.
// EMPTY_MARK represents the blank M5 field in the second record.
const student_t students[NUM_STUDENT_RECORDS] = {
    { .ID = 0x8A, .records = {15,  8,  9, 20, 45} },
    { .ID = 0x8C, .records = {12,  9,  6, 15, EMPTY_MARK} },
    { .ID = 0x8D, .records = {15, 10, 10, 18, 55} },
    { .ID = 0x8F, .records = {10,  5,  7, 12, 45} },
    { .ID = 0x91, .records = {10, 10,  0,  0,  0} },
    { .ID = 0x91, .records = {10, 10, 11, 15, 40} },
    { .ID = 0x93, .records = {20, 10, 10, 15, 30} },
    { .ID = 0x9C, .records = {10,  5,  6,  5, 25} }
};

int main(void) {

    // STEP 1: Copy the raw dataset from IMEM to DMEM and replace
    // every negative mark, which represents an empty field, with zero.
    for (int i = 0; i < NUM_STUDENT_RECORDS; i++) {
        processed_students[i].ID = students[i].ID;

        for (int j = 0; j < MARK_LEN; j++) {
            int8_t mark = students[i].records[j];

            if (mark < 0) { // Enpty
                processed_students[i].records[j] = 0;
            } else {
                processed_students[i].records[j] = (uint8_t)mark;
            }
        }

        // The total is calculated during STEP 2.
        processed_students[i].total = 0;
    }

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