#include "raster.h"
#include "scene7.h"

#include <stdint.h>
#include <stdio.h>
#include <time.h>

static uint64_t monotonic_ns(void)
{
    struct timespec time;
    if (clock_gettime(CLOCK_MONOTONIC, &time) != 0)
        return 0;
    return (uint64_t)time.tv_sec * UINT64_C(1000000000) +
           (uint64_t)time.tv_nsec;
}

static uint32_t framebuffer_checksum(const volatile uint8_t *pixels,
                                     uint32_t *nonzero)
{
    uint32_t checksum = 0;
    uint32_t count = 0;
    for (uint32_t i = 0; i < PIXELS; ++i) {
        checksum = checksum * 33u + pixels[i];
        if (pixels[i]) ++count;
    }
    *nonzero = count;
    return checksum;
}

int main(void)
{
    static volatile uint8_t framebuffer[2][PIXELS];
    int correct = 1;

    printf("CPU four-frame double-buffer benchmark\n");
    for (uint32_t frame = 0; frame < SCENE7_FRAME_COUNT; ++frame) {
        volatile uint8_t *back = framebuffer[frame & 1u];
        uint64_t render_start = monotonic_ns();

        for (int i = 0; i < PIXELS; ++i)
            back[i] = 0;

        Stats stats[SCENE7_COUNT];
        for (int i = 0; i < SCENE7_COUNT; ++i) {
            Triangle triangle = scene7_triangle_for_frame(frame, i);
            stats[i] = rasterize(&triangle, back);
        }
        uint64_t render_ns = monotonic_ns() - render_start;

        uint32_t nonzero;
        uint32_t checksum = framebuffer_checksum(back, &nonzero);
        int frame_correct =
            nonzero == scene7_expected_nonzero[frame] &&
            checksum == scene7_expected_checksum[frame];
        for (int i = 0; i < SCENE7_COUNT; ++i)
            frame_correct = frame_correct &&
                            stats[i].tested == scene7_tested[i] &&
                            stats[i].covered == scene7_covered[i];
        correct = correct && frame_correct;

        printf("frame=%u buffer=%u render_time_ns=%llu nonzero=%u "
               "checksum=0x%08x correctness=%s\n",
               (unsigned)frame, (unsigned)(frame & 1u),
               (unsigned long long)render_ns, (unsigned)nonzero,
               (unsigned)checksum, frame_correct ? "PASS" : "FAIL");
    }

    printf("animation_correctness=%s\n", correct ? "PASS" : "FAIL");
    return correct ? 0 : 1;
}
