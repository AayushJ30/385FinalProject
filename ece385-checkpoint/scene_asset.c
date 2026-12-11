#include "scene_asset.h"

uint32_t scene_u32(const volatile uint8_t *p)
{
    /* ddr assets are little endian even when the cpu is configured differently. */
    return (uint32_t)p[0] | (uint32_t)p[1] << 8 |
           (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24;
}

static int scene_i16(const volatile uint8_t *p)
{
    unsigned value = p[0] | (unsigned)p[1] << 8;
    return value >= 0x8000u ? (int)value - 0x10000 : (int)value;
}

int scene_open(SceneAsset *s, const volatile void *data, size_t capacity)
{
    /* only keep the pointer after the fixed header has passed its basic checks. */
    const volatile uint8_t *p = data;
    if (capacity < SCENE_HEADER_BYTES || scene_u32(p) != SCENE_MAGIC)
        return 0;
    s->data = p;
    s->frames = scene_u32(p + 4);
    s->bytes = scene_u32(p + 8);
    return s->frames && s->frames <= SCENE_MAX_FRAMES &&
           scene_u32(p + 12) == SCENE_HEADER_BYTES &&
           s->bytes <= capacity && s->bytes <= SCENE_CAPACITY &&
           s->bytes >= SCENE_HEADER_BYTES + s->frames * SCENE_ENTRY_BYTES;
}

int scene_frame(const SceneAsset *s, uint32_t index, SceneFrame *f)
{
    if (index >= s->frames) return 0;
    const volatile uint8_t *p = s->data + SCENE_HEADER_BYTES + index * SCENE_ENTRY_BYTES;
    f->offset = scene_u32(p);
    f->count = scene_u32(p + 4);
    f->checksum = scene_u32(p + 8);
    f->nonzero = scene_u32(p + 12);
    return !(f->offset & 15u) && f->count <= SCENE_MAX_TRIANGLES &&
           f->offset >= SCENE_HEADER_BYTES + s->frames * SCENE_ENTRY_BYTES &&
           f->offset <= s->bytes &&
           f->count <= (s->bytes - f->offset) / SCENE_RECORD_BYTES &&
           f->nonzero <= PIXELS;
}

int video_open(SceneAsset *scene, const volatile void *data, size_t capacity)
{
    if (!scene_open(scene, data, capacity)) return 0;
    for (uint32_t index = 0; index < scene->frames; ++index) {
        SceneFrame frame;
        if (!scene_frame(scene, index, &frame) || frame.count > VIDEO_MAX_TRIANGLES) return 0;
    }
    return 1;
}

/* call after a completed swap, before starting the next render interval. */
void video_next(VideoPlayback *playback, uint32_t requested, uint32_t frame_count)
{
    requested &= 1u;
    if (requested != playback->video) {
        playback->video = requested;
        playback->frame = 0;
    } else {
        playback->frame = playback->frame + 1 == frame_count ? 0 : playback->frame + 1;
    }
}

int scene_triangle(const SceneAsset *s, const SceneFrame *f,
                   uint32_t index, Triangle *t, int *active)
{
    /* records are decoded directly from ddr so no whole-frame copy is needed. */
    if (index >= f->count) return 0;
    const volatile uint8_t *p = s->data + f->offset + index * SCENE_RECORD_BYTES;
    for (int i = 0; i < 3; ++i) {
        int x = scene_i16(p + 4*i);
        int y = scene_i16(p + 4*i + 2);
        /* the existing 32-bit edge arithmetic is safe for signed 14-bit raw coordinates. */
        if (x < -8192 || x > 8191 || y < -8192 || y > 8191) return 0;
        t->v[i].x = (int16_t)x;
        t->v[i].y = (int16_t)y;
    }
    t->color = p[12];
    *active = p[13] & 1;
    return !(p[13] & 254) && !p[14] && !p[15];
}

int scene_render(const SceneAsset *s, uint32_t index,
                 volatile uint8_t *pixels, Stats *stats, SceneFrame *frame)
{
    *stats = (Stats){0, 0};
    for (unsigned i = 0; i < PIXELS; ++i) pixels[i] = 0;
    if (!scene_frame(s, index, frame)) return 0;
    for (uint32_t i = 0; i < frame->count; ++i) {
        Triangle triangle;
        int active;
        if (!scene_triangle(s, frame, i, &triangle, &active)) return 0;
        if (active) {
            Stats one = rasterize(&triangle, pixels);
            stats->tested += one.tested;
            stats->covered += one.covered;
        }
    }
    return 1;
}

uint32_t scene_checksum(const volatile uint8_t *pixels, uint32_t *nonzero)
{
    uint32_t hash = 0;
    *nonzero = 0;
    for (unsigned i = 0; i < PIXELS; ++i) {
        uint8_t p = pixels[i];
        hash = hash * 33u + p;
        *nonzero += p != 0;
    }
    return hash;
}
