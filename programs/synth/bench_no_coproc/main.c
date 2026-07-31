// Benchmark Program
//  - Written by z5488646 for the UNSW COMP3211 Design Project, 26T2.

// Despite everything, it's still C.

// We finally arrive at the benchmark program! This makes use of structs and a few other fun to debug data structures,
// hence why we do it last.

// NOTE: If you declare any global variables, you must do so either as constants (with const pre-pended) or without initial
// values. If you don't do this, then C will expect that DMEM has been pre-loaded with those values, which is not permitted
// and will be discarded when you load it to the Basys3.

#include <stdint.h>

#define MARK_LEN 5
#define NUM_STUDENT_RECORDS 6

// Returns the larger of the two values.
static int max(int a, int b) {
    return a > b ? a : b;
}

typedef struct {
    uint8_t ID;
    uint8_t records[MARK_LEN];
} student_t;

// Some bogus data. Hilariously, this entire file gets optimized out if it's compiled correctly.
const student_t students[NUM_STUDENT_RECORDS] = {
    { .ID = 1, .records = { 7, 20, 12, 5,  12} },
    { .ID = 2, .records = {16,  1, 12,  8,  8} },
    { .ID = 3, .records = {12,  3, 16, 20,  1} },
    { .ID = 4, .records = { 9, 19,  2, 17, 19} },
    { .ID = 5, .records = { 7, 17, 11, 4,  18} },
    { .ID = 3, .records = {18,  8, 14, 18, 10} }
};

int main(void) {

    // STEP 1: Replace empty fields with zero.

    // Since we can't easily mark them as empty, any negative mark is an indication of
    // an 'empty' grade. Before we do anything though, we need to copy the array of
    // records out of the read only segment which it will get placed in and into DMEM
    // so we can tinker with it.
    student_t student_table[NUM_STUDENT_RECORDS];

    for (int i = 0; i < NUM_STUDENT_RECORDS; i++) {
        student_table[i] = students[i];

        for (int j = 0; j < MARK_LEN; j++) {
            student_table[i].records[j] = max(0, students[i].records[j]);
        }
    }

    // STEP 2: Calculate the total mark of each record, requiring yet another array.
    int totals[NUM_STUDENT_RECORDS];

    for (int i = 0; i < NUM_STUDENT_RECORDS; i++) {
        totals[i] = 0;
        for (int j = 0; j < MARK_LEN; j++) {
            totals[i] += student_table[i].records[j];
        }
    }

    // STEP 3: Remove duplicates. We will do this by the extremely lazy O(n^2) method to
    // avoid implementing a hash map.

    int duplicate_flags[NUM_STUDENT_RECORDS] = { 0 };

    for (int i = 0; i < NUM_STUDENT_RECORDS; i++) {
        for (int j = 0; j < i; j++) {
            if (i == j) {
                continue;
            }

            if (student_table[i].ID == student_table[j].ID) {
                if (totals[i] > totals[j]) {
                    duplicate_flags[i] = 0;
                    duplicate_flags[j] = 1;
                } else {
                    duplicate_flags[i] = 1;
                    duplicate_flags[j] = 0;
                }
            }
        }
    }

    // STEP 4: Take the average of the non-duplicated scores.

    int grand_total = 0;

    for (int i = 0; i < NUM_STUDENT_RECORDS; i++) {
        if (duplicate_flags[i]) {
            continue;
        }

        grand_total += totals[i];
    }

    // We don't implement the multiplication extension in this project. Luckily,
    // one of the dividends of using GCC is that it implements a software routine
    // to handle this for us.
    // grand_total /= NUM_STUDENT_RECORDS;

    // TODO don't do this - this is only to validate that the code works.
    __asm volatile (
        "mv s2, %0\n\t"
        :
        : "r" (grand_total)
        : "s2"
    );

    for (;;) {

    }

    return 0;
}