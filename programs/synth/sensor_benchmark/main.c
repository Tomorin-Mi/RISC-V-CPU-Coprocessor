/*
 * SensorBench - -- Written by z5531794 for the UNSW COMP3211 Design Project, 2026 T2.
 
 * The 64 entries are synthetic sensor risk scores, not physical units.
 *
 *   combined[i] = temperature[i] + smoke[i]          VADD
 *   scaled[i]   = combined[i] * sensitivity          VSCALE
 *   risk[i]     = min(scaled[i], 64)                 VCLIP
 *
 * Build with USE_COPROCESSOR=0 for Case 1 and USE_COPROCESSOR=1 for Case 2.
 */

#include <stddef.h>
#include <stdint.h>

#ifndef USE_COPROCESSOR
#define USE_COPROCESSOR 0
#endif

#if defined(HOST_TEST) && HOST_TEST
#include <stdio.h>
#endif

#define SAMPLE_COUNT 64u
#define PAGE_SIZE 16u
#define ALARM_THRESHOLD 48u
#define CLIP_MAX 64u

#define COPROC_STATUS_ADDR 0xC0000FFFu
#define IO_SEGOUT_LO_ADDR  0x00004001u
#define IO_LED_LO_ADDR     0x00004003u
#define IO_SWITCH_LO_ADDR  0x00004005u

static const uint8_t temperature_scores[SAMPLE_COUNT] = {
     4, 6, 8, 6,10, 7,12, 7,14, 9, 5,11, 8,15,10, 3,
    14,15,17,18,20,21,23,24,19,20,22,23,25,26,16,17,
    10,11,12,13,14,15,16,17,18,19,20,17,15,14,13,12,
    16,18,20,22,24,26,28,30,32,27,25,23,21,19,17,15
};

static const uint8_t smoke_scores[SAMPLE_COUNT] = {
     1, 2, 4, 1, 5, 3, 6, 2, 6, 4, 1, 5, 3, 7, 4, 1,
     4, 5, 5, 6, 6, 7, 7, 8, 6, 7, 7, 8, 8, 9, 5, 6,
     6, 8,10,12,14,16,18,20,22,24,26,18,15,13,11, 9,
    12,14,16,18,20,22,24,26,28,23,21,19,17,15,13,11
};

typedef struct {
    uint8_t temperature[SAMPLE_COUNT];       /* base +   0 */
    uint8_t smoke[SAMPLE_COUNT];             /* base +  64 */
    uint8_t combined[SAMPLE_COUNT];          /* base + 128 */
    uint8_t scaled[SAMPLE_COUNT];            /* base + 192 */
    uint8_t risk[SAMPLE_COUNT];              /* base + 256 */
} workspace_t;

typedef struct {
    uint32_t sensitivity;
    uint32_t sum;
    uint32_t alarm_count;
    uint32_t maxed_count;
    uint32_t maximum;
    uint32_t hash;
    uint32_t passed;
    uint32_t done;
} report_t;

typedef struct {
    uint32_t sum;
    uint32_t alarm_count;
    uint32_t maxed_count;
    uint32_t maximum;
    uint32_t hash;
} expected_t;

static const expected_t expected[3] = {
    { 1754u,  5u,  0u, 60u, 0xE783FFE0u },
    { 3090u, 39u, 22u, 64u, 0x45B8D218u },
    { 3601u, 52u, 43u, 64u, 0x09ACC007u }
};

volatile workspace_t workspace;
volatile report_t report;

_Static_assert(sizeof(workspace_t) == 320u, "workspace size changed");
_Static_assert(offsetof(workspace_t, smoke) == 64u, "smoke offset changed");
_Static_assert(offsetof(workspace_t, combined) == 128u, "combined offset changed");
_Static_assert(offsetof(workspace_t, scaled) == 192u, "scaled offset changed");
_Static_assert(offsetof(workspace_t, risk) == 256u, "risk offset changed");

static uint32_t normalise_sensitivity(uint32_t switch_value) {
    static const uint32_t sensitivity_table[4] = {
        1u, 2u, 3u, 3u
    };
    uint32_t selection = switch_value & 3u;
    return sensitivity_table[selection];
}

static void copy_inputs_to_dmem(void) {
    uint32_t i;
    for (i = 0u; i < SAMPLE_COUNT; i++) {
        workspace.temperature[i] = temperature_scores[i];
        workspace.smoke[i] = smoke_scores[i];
    }
}


#if USE_COPROCESSOR && !(defined(HOST_TEST) && HOST_TEST)
static void wait_for_coprocessor(void) {
    volatile uint8_t *status =
        (volatile uint8_t *)(uintptr_t)COPROC_STATUS_ADDR;

    while (*status == 0u) {
        __asm__ volatile ("nop");
    }
}

static void run_preprocessing(uint32_t sensitivity) {
    volatile uint8_t *status =
        (volatile uint8_t *)(uintptr_t)COPROC_STATUS_ADDR;
    uint32_t unused = 0u;

    /*
     * Custom S-type format used by the current branch:
     *   rs1 = source A, rs2 = source B or scalar,
     *   destination = rs1 + signed 12-bit immediate.
     */
    *status = 0u;
    __asm__ volatile (".insn s 0x0b, 0, %0, 128(%1)"
                      : : "r" (workspace.smoke),
                          "r" (workspace.temperature) : "memory");
    wait_for_coprocessor();

    *status = 0u;
    __asm__ volatile (".insn s 0x0b, 1, %0, 64(%1)"
                      : : "r" (sensitivity),
                          "r" (workspace.combined) : "memory");
    wait_for_coprocessor();

    *status = 0u;
    __asm__ volatile (".insn s 0x0b, 2, %0, 64(%1)"
                      : : "r" (unused),
                          "r" (workspace.scaled) : "memory");
    wait_for_coprocessor();
}

#else
static void run_preprocessing(uint32_t sensitivity) {
    uint32_t i;

    /* CPU-only implementation, also used as the host coprocessor model. */
    for (i = 0u; i < SAMPLE_COUNT; i++) {
        workspace.combined[i] =
            (uint8_t)(workspace.temperature[i] + workspace.smoke[i]);
    }

    for (i = 0u; i < SAMPLE_COUNT; i++) {
        uint32_t input = workspace.combined[i];
        uint32_t scaled = input;
        if (sensitivity >= 2u) {
            scaled += input;
        }
        if (sensitivity == 3u) {
            scaled += input;
        }
        workspace.scaled[i] = (uint8_t)scaled;
    }

    for (i = 0u; i < SAMPLE_COUNT; i++) {
        uint8_t value = workspace.scaled[i];
        workspace.risk[i] = value > CLIP_MAX ? CLIP_MAX : value;
    }
}
#endif

static void verify_results(uint32_t sensitivity) {
    const expected_t *golden = &expected[sensitivity - 1u];
    uint32_t i;
    uint32_t sum = 0u;
    uint32_t alarm_count = 0u;
    uint32_t maxed_count = 0u;
    uint32_t maximum = 0u;
    uint32_t hash = 0x13579BDFu;

    for (i = 0u; i < SAMPLE_COUNT; i++) {
        uint32_t value = workspace.risk[i];
        sum += value;
        alarm_count += value >= ALARM_THRESHOLD ? 1u : 0u;
        maxed_count += value == CLIP_MAX ? 1u : 0u;
        if (value > maximum) {
            maximum = value;
        }
        hash = (hash << 5) | (hash >> 27);
        hash ^= value ^ i;
    }

    report.sensitivity = sensitivity;
    report.sum = sum;
    report.alarm_count = alarm_count;
    report.maxed_count = maxed_count;
    report.maximum = maximum;
    report.hash = hash;
    report.passed = (sum == golden->sum &&
                     alarm_count == golden->alarm_count &&
                     maxed_count == golden->maxed_count &&
                     maximum == golden->maximum &&
                     hash == golden->hash) ? 1u : 0u;
    report.done = 1u;
}

static uint16_t alarm_mask_for_page(uint32_t page) {
    uint32_t i;
    uint16_t mask = 0u;
    uint32_t base = (page & 3u) * PAGE_SIZE;

    for (i = 0u; i < PAGE_SIZE; i++) {
        if (workspace.risk[base + i] >= ALARM_THRESHOLD) {
            mask = (uint16_t)(mask | (uint16_t)(1u << i));
        }
    }
    return mask;
}

#if defined(HOST_TEST) && HOST_TEST
static void print_report(uint32_t sensitivity) {
    uint32_t page;
    printf("\nSensorBench %s, sensitivity x%lu\n",
           USE_COPROCESSOR ? "CPU + coprocessor model" : "CPU only",
           (unsigned long)sensitivity);
    puts("page | 16 final risk scores                               | alarm LEDs");
    puts("-----+----------------------------------------------------+-----------");

    for (page = 0u; page < 4u; page++) {
        uint32_t i;
        printf("  %lu  |", (unsigned long)page);
        for (i = 0u; i < PAGE_SIZE; i++) {
            printf(" %2u", workspace.risk[page * PAGE_SIZE + i]);
        }
        printf(" | 0x%04X\n", alarm_mask_for_page(page));
    }

    printf("sum=%lu, alarms=%lu, at_max=%lu, maximum=%lu, hash=0x%08lX\n",
           (unsigned long)report.sum,
           (unsigned long)report.alarm_count,
           (unsigned long)report.maxed_count,
           (unsigned long)report.maximum,
           (unsigned long)report.hash);
    printf("OVERALL: %s\n", report.passed ? "PASS" : "FAIL");
}
#else
static uint8_t read_switches(void) {
    return *(volatile uint8_t *)(uintptr_t)IO_SWITCH_LO_ADDR;
}

static void write16(uint32_t address, uint16_t value) {
    volatile uint8_t *p = (volatile uint8_t *)(uintptr_t)address;
    p[0] = (uint8_t)value;
    p[1] = (uint8_t)(value >> 8);
}

static void expose_results(void) {
    uint32_t alarms = report.alarm_count;
    uint32_t sum = report.sum;
    uint32_t hash = report.hash;
    uint32_t passed = report.passed;
    uint32_t sensitivity = report.sensitivity;

    __asm__ volatile (
        "mv s2, %0\n\t"
        "mv s3, %1\n\t"
        "mv s4, %2\n\t"
        "mv s5, %3\n\t"
        "mv s6, %4\n\t"
        : : "r" (alarms), "r" (sum), "r" (hash),
            "r" (passed), "r" (sensitivity)
        : "s2", "s3", "s4", "s5", "s6");
}
#endif

int main(void)
{
#if defined(HOST_TEST) && HOST_TEST
    uint32_t switch_selection;
    uint32_t all_passed = 1u;

    /* The host test checks every switch-selectable sensitivity. */
    for (switch_selection = 0u; switch_selection < 3u; switch_selection++) {
        uint32_t sensitivity = normalise_sensitivity(switch_selection);
        report.done = 0u;
        copy_inputs_to_dmem();
        run_preprocessing(sensitivity);
        verify_results(sensitivity);
        print_report(sensitivity);
        all_passed &= report.passed;
    }
    return all_passed ? 0 : 1;
#else
    uint32_t sensitivity = normalise_sensitivity(read_switches());

    report.done = 0u;
    copy_inputs_to_dmem();
    run_preprocessing(sensitivity);
    verify_results(sensitivity);
    expose_results();

    if (report.passed == 0u) {
        write16(IO_SEGOUT_LO_ADDR, 9999u);
        write16(IO_LED_LO_ADDR, 0xDEADu);
        for (;;) {
            __asm__ volatile ("nop");
        }
    }

    /* Seven-segment shows the alarm count. SW[3:2] selects the live LED page. */
    write16(IO_SEGOUT_LO_ADDR, (uint16_t)report.alarm_count);
    for (;;) {
        uint32_t page = ((uint32_t)read_switches() >> 2) & 3u;
        write16(IO_LED_LO_ADDR, alarm_mask_for_page(page));
    }
#endif
}
