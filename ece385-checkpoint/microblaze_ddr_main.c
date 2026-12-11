#include "scene_asset.h"
#include "platform.h"
#include "xgpio_l.h"
#include "xil_cache.h"
#include "xil_io.h"
#include "xil_printf.h"
#include "xparameters.h"
#ifndef DDR_HW_LOADER
#include "xtmrctr_l.h"
#endif

#ifndef FRAMEBUFFER_BASE
#define FRAMEBUFFER_BASE XPAR_AXI_BRAM_CTRL_0_S_AXI_BASEADDR
#endif
#ifndef TIMER_BASE
#define TIMER_BASE XPAR_AXI_TIMER_0_BASEADDR
#endif
#ifndef CONTROL_BASE
#define CONTROL_BASE XPAR_AXI_GPIO_0_BASEADDR
#endif
#ifndef STATUS_BASE
#define STATUS_BASE XPAR_AXI_GPIO_1_BASEADDR
#endif
#ifndef RENDER_CLOCK_HZ
#define RENDER_CLOCK_HZ 100000000u
#endif
#ifndef VIDEO_STATUS_BASE
#define VIDEO_STATUS_BASE 0x40020000u
#endif

#ifndef DDR_HW_LOADER
/* sample at least once per triangle and during waits to extend timer wraps. */
static uint64_t ticks(void)
{
    static uint32_t previous;
    static uint64_t total;
    uint32_t now = XTmrCtr_GetTimerCounterReg(TIMER_BASE, 0);
    total += (uint32_t)(now - previous);
    previous = now;
    return total;
}

#endif

static void print_u64(uint64_t value)
{
    char text[21];
    unsigned n = sizeof text - 1;
    text[n] = 0;
    do { text[--n] = '0' + value % 10; value /= 10; } while (value);
    xil_printf("%s", text + n);
}

int main(void)
{
    init_platform();
    /* use uncached data accesses for the baseline comparison and jtag visibility. */
    Xil_DCacheDisable();
    XGpio_WriteReg(CONTROL_BASE, XGPIO_DATA_OFFSET, 0);
    XGpio_WriteReg(CONTROL_BASE, XGPIO_TRI_OFFSET, 0);
    SceneAsset videos[2];
    if (!video_open(&videos[0], (const volatile void *)(uintptr_t)SCENE_DDR_BASE, VIDEO1_CAPACITY) ||
        !video_open(&videos[1], (const volatile void *)(uintptr_t)VIDEO2_BASE, VIDEO2_CAPACITY)) {
        xil_printf("invalid video assets; load both videos with load_videos.tcl before running\r\n");
        return 1;
    }
    XGpio_WriteReg(VIDEO_STATUS_BASE, XGPIO_TRI_OFFSET, 0xffffffffu);
    xil_printf("videos loaded video1_frames=%u video2_frames=%u active_video=1\r\n",
               (unsigned)videos[0].frames, (unsigned)videos[1].frames);
#ifdef DDR_HW_LOADER
    /* geometry is read by the axi hardware reader after this single enable write. */
    XGpio_WriteReg(STATUS_BASE, XGPIO_TRI_OFFSET, 0xffffffffu);
    uint32_t previous_done = XGpio_ReadReg(STATUS_BASE, XGPIO_DATA_OFFSET) >> 31;
    uint32_t previous_video_status = 0;
    XGpio_WriteReg(CONTROL_BASE, XGPIO_DATA_OFFSET, 1);
    for (;;) {
        uint32_t status;
        /* restore the frame selector before polling for the next completion. */
        XGpio_WriteReg(CONTROL_BASE, XGPIO_DATA_OFFSET, 1);
        do {
            uint32_t selection = XGpio_ReadReg(VIDEO_STATUS_BASE, XGPIO_DATA_OFFSET) & 3u;
            if (selection != previous_video_status) {
                xil_printf("hw requested_video=%u active_video=%u\r\n",
                           (unsigned)((selection & 1u) + 1), (unsigned)((selection >> 1) + 1));
                previous_video_status = selection;
            }
            status = XGpio_ReadReg(STATUS_BASE, XGPIO_DATA_OFFSET);
        } while ((status >> 31) == previous_done);
        previous_done = status >> 31;
        uint32_t frame = status & 0x7fffffffu;
        uint32_t tested, covered, render_low, render_high, wait_low, wait_high;
        XGpio_WriteReg(CONTROL_BASE, XGPIO_DATA_OFFSET, 1 | (1u << 1));
        tested = XGpio_ReadReg(STATUS_BASE, XGPIO_DATA_OFFSET) & 0x7fffffffu;
        XGpio_WriteReg(CONTROL_BASE, XGPIO_DATA_OFFSET, 1 | (2u << 1));
        covered = XGpio_ReadReg(STATUS_BASE, XGPIO_DATA_OFFSET) & 0x7fffffffu;
        XGpio_WriteReg(CONTROL_BASE, XGPIO_DATA_OFFSET, 1 | (3u << 1));
        render_low = XGpio_ReadReg(STATUS_BASE, XGPIO_DATA_OFFSET) & 0x7fffffffu;
        XGpio_WriteReg(CONTROL_BASE, XGPIO_DATA_OFFSET, 1 | (4u << 1));
        render_high = XGpio_ReadReg(STATUS_BASE, XGPIO_DATA_OFFSET) & 0x7fffffffu;
        XGpio_WriteReg(CONTROL_BASE, XGPIO_DATA_OFFSET, 1 | (5u << 1));
        wait_low = XGpio_ReadReg(STATUS_BASE, XGPIO_DATA_OFFSET) & 0x7fffffffu;
        XGpio_WriteReg(CONTROL_BASE, XGPIO_DATA_OFFSET, 1 | (6u << 1));
        wait_high = XGpio_ReadReg(STATUS_BASE, XGPIO_DATA_OFFSET) & 0x7fffffffu;
        uint64_t render = ((uint64_t)render_high << 32) | render_low;
        uint64_t wait = ((uint64_t)wait_high << 32) | wait_low;
        xil_printf("hw frame=%u tested=%u covered=%u writes=%u render_cycles=", (unsigned)frame,
                   (unsigned)tested, (unsigned)covered, (unsigned)covered);
        print_u64(render);
        xil_printf(" render_us="); print_u64(render * 1000000ull / RENDER_CLOCK_HZ);
        xil_printf(" render_fps_milli="); print_u64(render ? 1000ull*RENDER_CLOCK_HZ/render : 0);
        xil_printf(" display_wait_cycles="); print_u64(wait);
        xil_printf(" frame_status=complete\r\n");
    }
#else
    XGpio_WriteReg(STATUS_BASE, XGPIO_TRI_OFFSET, 0xffffffffu);
    XTmrCtr_SetControlStatusReg(TIMER_BASE, 0, 0);
    XTmrCtr_SetLoadReg(TIMER_BASE, 0, 0);
    XTmrCtr_LoadTimerCounterReg(TIMER_BASE, 0);
    XTmrCtr_SetControlStatusReg(TIMER_BASE, 0, XTC_CSR_ENABLE_TMR_MASK | XTC_CSR_AUTO_RELOAD_MASK);
    uint32_t control = 0, ack = 0, back_buffer = 1;
    VideoPlayback playback = {0, 0};
    for (;;) {
        uint32_t index = playback.frame;
        const SceneAsset *scene = &videos[playback.video];
        volatile uint8_t *back = (volatile uint8_t *)(uintptr_t)(FRAMEBUFFER_BASE + back_buffer*PIXELS);
        uint64_t start = ticks();
        for (unsigned p = 0; p < PIXELS; ++p) back[p] = 0;
        DATA_SYNC;
        uint64_t clear = ticks() - start;
        SceneFrame frame;
        Stats total = {0, 0};
        if (!scene_frame(scene, index, &frame) || frame.count > VIDEO_MAX_TRIANGLES) return 2;
        for (uint32_t i = 0; i < frame.count; ++i) {
            Triangle triangle;
            int active;
            if (!scene_triangle(scene, &frame, i, &triangle, &active)) return 3;
            if (active) {
                Stats one = rasterize(&triangle, back);
                total.tested += one.tested;
                total.covered += one.covered;
            }
            (void)ticks();
        }
        DATA_SYNC;
        uint64_t render = ticks() - start;
        uint32_t nonzero, hash = scene_checksum(back, &nonzero);
        if (hash != frame.checksum || nonzero != frame.nonzero) {
            xil_printf("FAIL frame=%u checksum=%x nonzero=%u\r\n", (unsigned)index, (unsigned)hash, (unsigned)nonzero);
            return 4;
        }
        control = (control | 1u) ^ 2u;
        uint64_t wait_start = ticks();
        XGpio_WriteReg(CONTROL_BASE, XGPIO_DATA_OFFSET, control);
        ack ^= 1;
        while ((XGpio_ReadReg(STATUS_BASE, XGPIO_DATA_OFFSET) & 1) != ack) {
            if (ticks() - wait_start > 2ull*RENDER_CLOCK_HZ) {
                xil_printf("swap timeout; reset the entire design before restarting\r\n");
                return 5;
            }
        }
        uint64_t wait = ticks() - wait_start;
        back_buffer ^= 1;
        xil_printf("cpu video=%u frame=%u triangles=%u tested=%u covered=%u writes=%u clear_cycles=",
                   (unsigned)(playback.video + 1), (unsigned)index, (unsigned)frame.count, (unsigned)total.tested,
                   (unsigned)total.covered, (unsigned)total.covered);
        print_u64(clear);
        xil_printf(" render_cycles="); print_u64(render);
        xil_printf(" render_us="); print_u64(render * 1000000ull / RENDER_CLOCK_HZ);
        xil_printf(" render_fps_milli="); print_u64(render ? 1000ull*RENDER_CLOCK_HZ/render : 0);
        xil_printf(" display_wait_cycles="); print_u64(wait);
        xil_printf(" checksum=%x nonzero=%u correctness=PASS\r\n", (unsigned)hash, (unsigned)nonzero);
        uint32_t requested = XGpio_ReadReg(VIDEO_STATUS_BASE, XGPIO_DATA_OFFSET) & 1u;
        uint32_t previous = playback.video;
        video_next(&playback, requested, scene->frames);
        if (playback.video != previous)
            xil_printf("cpu requested_video=%u active_video=%u next_frame=0\r\n",
                       (unsigned)(requested + 1), (unsigned)(playback.video + 1));
    }
#endif
}
