#include "raster.h"
#include "scene7.h"

#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <time.h>

static uint64_t monotonic_ns(void)
{
    struct timespec time;
    if (clock_gettime(CLOCK_MONOTONIC, &time) != 0)
        return 0;
    return (uint64_t)time.tv_sec * UINT64_C(1000000000) +
           (uint64_t)time.tv_nsec;
}

static int edge(Vertex a, Vertex b, int x, int y)
{
    return (b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x);
}

static int pixel_floor(int value)
{
    return (value - (value < 0 ? 15 : 0)) / 16;
}

static void triangle_bounds(const Triangle *triangle,
                            int *left, int *top, int *right, int *bottom)
{
    *left = WIDTH;
    *top = HEIGHT;
    *right = -1;
    *bottom = -1;

    for (int i = 0; i < 3; ++i) {
        int x = pixel_floor(triangle->v[i].x);
        int y = pixel_floor(triangle->v[i].y);
        if (x < *left) *left = x;
        if (x > *right) *right = x;
        if (y < *top) *top = y;
        if (y > *bottom) *bottom = y;
    }

    if (*left < 0) *left = 0;
    if (*top < 0) *top = 0;
    if (*right >= WIDTH) *right = WIDTH - 1;
    if (*bottom >= HEIGHT) *bottom = HEIGHT - 1;

    if (!edge(triangle->v[0], triangle->v[1],
              triangle->v[2].x, triangle->v[2].y) ||
        *left > *right || *top > *bottom) {
        *left = 0;
        *top = 0;
        *right = -1;
        *bottom = -1;
    }
}

static uint32_t framebuffer_checksum(const volatile uint8_t *pixels,
                                     uint32_t *nonzero)
{
    uint32_t checksum = 0;
    uint32_t count = 0;
    for (uint32_t i = 0; i < PIXELS; ++i) {
        uint8_t pixel = pixels[i];
        checksum = checksum * 33u + pixel;
        if (pixel) ++count;
    }
    *nonzero = count;
    return checksum;
}

int main(void)
{
    static volatile uint8_t framebuffer[PIXELS];
    Stats stats[SCENE7_COUNT];
    uint64_t triangle_ns[SCENE7_COUNT];

    /* The interval begins before clearing and ends after the last write. */
    uint64_t render_start = monotonic_ns();
    for (int i = 0; i < PIXELS; ++i)
        framebuffer[i] = 0;
    uint64_t clear_end = monotonic_ns();

    for (int i = 0; i < SCENE7_COUNT; ++i) {
        uint64_t triangle_start = monotonic_ns();
        Triangle triangle = scene7_triangle_for_frame(0, i);
        stats[i] = rasterize(&triangle, framebuffer);
        triangle_ns[i] = monotonic_ns() - triangle_start;
    }
    uint64_t render_end = monotonic_ns();

    uint32_t nonzero;
    uint32_t checksum = framebuffer_checksum(framebuffer, &nonzero);
    int correct = nonzero == scene7_expected_nonzero[0] &&
                  checksum == scene7_expected_checksum[0];

    printf("CPU seven-triangle software rasterizer\n");
    printf("framebuffer=%dx%d bytes=%d\n", WIDTH, HEIGHT, PIXELS);

    for (int i = 0; i < SCENE7_COUNT; ++i) {
        Triangle triangle = scene7_triangle_for_frame(0, i);
        int left, top, right, bottom;
        triangle_bounds(&triangle, &left, &top, &right, &bottom);
        int tested = right >= left && bottom >= top
                         ? (right - left + 1) * (bottom - top + 1)
                         : 0;
        int triangle_correct = stats[i].tested == scene7_tested[i] &&
                               stats[i].covered == scene7_covered[i] &&
                               stats[i].tested == (uint32_t)tested;
        correct = correct && triangle_correct;

        printf("triangle=%d bbox=(%d,%d)-(%d,%d) tested=%u covered=%u "
               "writes=%u time_ns=%llu correctness=%s\n",
               i, left, top, right, bottom,
               (unsigned)stats[i].tested, (unsigned)stats[i].covered,
               (unsigned)stats[i].covered,
               (unsigned long long)triangle_ns[i],
               triangle_correct ? "PASS" : "FAIL");
    }

    printf("clear_bytes=%d clear_time_ns=%llu\n",
           PIXELS, (unsigned long long)(clear_end - render_start));
    printf("render_time_ns=%llu\n",
           (unsigned long long)(render_end - render_start));
    printf("nonzero=%u checksum=0x%08x expected_nonzero=%u "
           "expected_checksum=0x%08x\n",
               (unsigned)nonzero, (unsigned)checksum,
               (unsigned)scene7_expected_nonzero[0],
               (unsigned)scene7_expected_checksum[0]);
    printf("correctness=%s\n", correct ? "PASS" : "FAIL");

    return correct ? 0 : 1;
}
