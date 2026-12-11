#pragma once

#include "raster.h"

enum { SCENE7_COUNT = 7 };
enum { SCENE7_FRAME_COUNT = 4 };

static const int16_t scene7_frame_shift[SCENE7_FRAME_COUNT] = {
    -384, -128, 128, 384
};

/* Keep this list in the same order as the hardware scene in scene.svh. */
static const Triangle scene7[SCENE7_COUNT] = {
    {{{   0, 3184}, {5120, 3184}, {   0, 3840}}, 0x29},
    {{{5120, 3184}, {5120, 3840}, {   0, 3840}}, 0x29},
    {{{2416, 2416}, {2704, 2416}, {2416, 3408}}, 0x88},
    {{{2704, 2416}, {2704, 3408}, {2416, 3408}}, 0x88},
    {{{2560, 1200}, {3632, 2944}, {1488, 2944}}, 0x0c},
    {{{2560,  800}, {3424, 2416}, {1696, 2416}}, 0x30},
    {{{2560,  400}, {3184, 1840}, {1936, 1840}}, 0x38}
};

/* apply the same horizontal tree translation used by the hardware scene. */
static Triangle scene7_triangle_for_frame(uint32_t frame, int triangle_index)
{
    Triangle triangle = scene7[triangle_index];
    if (triangle_index >= 2) {
        int16_t shift = scene7_frame_shift[frame % SCENE7_FRAME_COUNT];
        for (int vertex = 0; vertex < 3; ++vertex)
            triangle.v[vertex].x += shift;
    }
    return triangle;
}

/* Reference values for every animated frame, used for board-side reporting. */
static const uint32_t scene7_tested[SCENE7_COUNT] = {
    13120, 13120, 1197, 1197, 14850, 11118, 7189
};

static const uint32_t scene7_covered[SCENE7_COUNT] = {
    6560, 6560, 559, 559, 7304, 5454, 3510
};

static const uint32_t scene7_expected_nonzero[SCENE7_FRAME_COUNT] = {
    23850, 23850, 23850, 23850
};

static const uint32_t scene7_expected_checksum[SCENE7_FRAME_COUNT] = {
    UINT32_C(0x9ca80544), UINT32_C(0x05887d44),
    UINT32_C(0x6c78f544), UINT32_C(0xb1796d44)
};
