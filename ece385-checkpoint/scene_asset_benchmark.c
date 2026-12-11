#define _POSIX_C_SOURCE 200809L
#include "scene_asset.h"
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

static uint64_t now_ns(void)
{
    struct timespec t;
    if (clock_gettime(CLOCK_MONOTONIC, &t)) exit(2);
    return (uint64_t)t.tv_sec*1000000000u + t.tv_nsec;
}

int main(int argc, char **argv)
{
    if (argc != 2) return 2;
    FILE *file = fopen(argv[1], "rb");
    if (!file || fseek(file, 0, SEEK_END)) return 2;
    long length = ftell(file);
    if (length < 16 || length > SCENE_CAPACITY || fseek(file, 0, SEEK_SET)) return 2;
    uint8_t *data = malloc((size_t)length);
    if (!data || fread(data, 1, (size_t)length, file) != (size_t)length) return 2;
    fclose(file);
    SceneAsset scene;
    if (!scene_open(&scene, data, (size_t)length)) return 3;
    static uint8_t buffers[2][PIXELS];
    /* include frame zero a second time to verify loop/reuse behavior. */
    for (uint32_t n = 0; n <= scene.frames; ++n) {
        uint32_t index = n % scene.frames;
        uint8_t *pixels = buffers[(n+1) & 1];
        Stats stats;
        SceneFrame frame;
        uint64_t start = now_ns();
        if (!scene_render(&scene, index, pixels, &stats, &frame)) return 4;
        uint64_t elapsed = now_ns() - start;
        uint32_t nonzero, hash = scene_checksum(pixels, &nonzero);
        if (hash != frame.checksum || nonzero != frame.nonzero) return 5;
        printf("frame=%u tested=%u covered=%u writes=%u checksum=%08x nonzero=%u render_ns=%llu PASS\n",
               index, stats.tested, stats.covered, stats.covered, hash, nonzero,
               (unsigned long long)elapsed);
    }
    free(data);
    return 0;
}
