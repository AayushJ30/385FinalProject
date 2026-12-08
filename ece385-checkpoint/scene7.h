#pragma once

#include "raster.h"

enum { SCENE7_COUNT = 7 };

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

/* Reference values for the fixed scene, used for board-side reporting. */
static const uint32_t scene7_tested[SCENE7_COUNT] = {
    13120, 13120, 1197, 1197, 14850, 11118, 7189
};

static const uint32_t scene7_covered[SCENE7_COUNT] = {
    6560, 6560, 559, 559, 7304, 5454, 3510
};

enum {
    SCENE7_EXPECTED_NONZERO = 23850
};

#define SCENE7_EXPECTED_CHECKSUM UINT32_C(0x9b3eb944)
