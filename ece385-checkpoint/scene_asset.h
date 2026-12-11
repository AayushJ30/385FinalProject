#pragma once
#include "raster.h"
#include <stddef.h>

/* little-endian disk layout; never serialize a native c struct. */
#define SCENE_MAGIC UINT32_C(0x31525453)
#define SCENE_MAX_FRAMES 65536u
#define SCENE_MAX_TRIANGLES 4096u
#define SCENE_CAPACITY UINT32_C(0x04000000)
#define SCENE_DDR_BASE UINT32_C(0x82000000)
#define VIDEO1_CAPACITY UINT32_C(0x02000000)
#define VIDEO2_BASE UINT32_C(0x84000000)
#define VIDEO2_CAPACITY UINT32_C(0x03fffff0)
#define VIDEO_MAX_TRIANGLES 1000u
typedef struct {
    uint32_t video, frame;
} VideoPlayback;
void video_next(VideoPlayback *playback, uint32_t requested, uint32_t frame_count);
enum { SCENE_HEADER_BYTES = 16, SCENE_ENTRY_BYTES = 16, SCENE_RECORD_BYTES = 16 };
typedef struct {
    const volatile uint8_t *data;
    uint32_t frames, bytes;
} SceneAsset;
typedef struct {
    uint32_t offset, count, checksum, nonzero;
} SceneFrame;
uint32_t scene_u32(const volatile uint8_t *p);
int scene_open(SceneAsset *scene, const volatile void *data, size_t capacity);
int video_open(SceneAsset *scene, const volatile void *data, size_t capacity);
int scene_frame(const SceneAsset *scene, uint32_t index, SceneFrame *frame);
int scene_triangle(const SceneAsset *scene, const SceneFrame *frame,
                   uint32_t index, Triangle *triangle, int *active);
int scene_render(const SceneAsset *scene, uint32_t index,
                 volatile uint8_t *pixels, Stats *stats, SceneFrame *frame);
uint32_t scene_checksum(const volatile uint8_t *pixels, uint32_t *nonzero);
