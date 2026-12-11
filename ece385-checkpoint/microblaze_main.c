#include "raster.h"
#include "scene7.h"
#include "platform.h"
#include "xgpio.h"
#include "xil_printf.h"
#include "xparameters.h"
#include "xtmrctr_l.h"

#ifndef FRAMEBUFFER_BASE
#define FRAMEBUFFER_BASE XPAR_AXI_BRAM_CTRL_0_S_AXI_BASEADDR
#endif
#ifndef TIMER_BASE
#define TIMER_BASE XPAR_AXI_TIMER_0_BASEADDR
#endif
#ifndef READY_BASE
#define READY_BASE XPAR_AXI_GPIO_0_BASEADDR
#endif
#ifndef STATUS_BASE
#define STATUS_BASE XPAR_AXI_GPIO_1_BASEADDR
#endif

enum {
    CONTROL_READY = 1u << 0,
    CONTROL_FRAME_DONE = 1u << 1,
    STATUS_SWAP_ACK = 1u << 0
};

static void wait_for_swap(uint32_t status_base, uint32_t expected_ack)
{
    while ((XGpio_ReadReg(status_base, XGPIO_DATA_OFFSET) & STATUS_SWAP_ACK)
           != expected_ack) {
    }
}

static uint32_t framebuffer_checksum(volatile uint8_t *pixels, uint32_t *nonzero)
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
    init_platform();
    XGpio_WriteReg(READY_BASE, XGPIO_TRI_OFFSET, 0);
    XGpio_WriteReg(READY_BASE, XGPIO_DATA_OFFSET, 0);
    XGpio_WriteReg(STATUS_BASE, XGPIO_TRI_OFFSET, 0xffffffffu);

    volatile uint8_t *framebuffer =
        (volatile uint8_t *)(uintptr_t)FRAMEBUFFER_BASE;
    uint32_t control = 0;
    uint32_t swap_ack =
        XGpio_ReadReg(STATUS_BASE, XGPIO_DATA_OFFSET) & STATUS_SWAP_ACK;
    int back_buffer = 1;
    uint32_t frame_idx = 0;

    for (;;) {
        volatile uint8_t *back = framebuffer + back_buffer * PIXELS;

        XTmrCtr_SetControlStatusReg(TIMER_BASE, 0, 0);
        XTmrCtr_SetLoadReg(TIMER_BASE, 0, 0);
        XTmrCtr_LoadTimerCounterReg(TIMER_BASE, 0);
        XTmrCtr_SetControlStatusReg(TIMER_BASE, 0,
                                     XTC_CSR_ENABLE_TMR_MASK);
        uint32_t before = XTmrCtr_GetTimerCounterReg(TIMER_BASE, 0);

        for (int i = 0; i < PIXELS; ++i)
            back[i] = 0;
        uint32_t clear_cycles =
            XTmrCtr_GetTimerCounterReg(TIMER_BASE, 0) - before;

        Stats stats[SCENE7_COUNT];
        uint32_t triangle_cycles[SCENE7_COUNT];
        for (int i = 0; i < SCENE7_COUNT; ++i) {
            uint32_t triangle_before =
                XTmrCtr_GetTimerCounterReg(TIMER_BASE, 0);
            Triangle triangle = scene7_triangle_for_frame(frame_idx, i);
            stats[i] = rasterize(&triangle, back);
            triangle_cycles[i] =
                XTmrCtr_GetTimerCounterReg(TIMER_BASE, 0) - triangle_before;
        }
        uint32_t cycles = XTmrCtr_GetTimerCounterReg(TIMER_BASE, 0) - before;
        uint32_t nonzero;
        uint32_t checksum = framebuffer_checksum(back, &nonzero);

        int correct = nonzero == scene7_expected_nonzero[frame_idx] &&
                      checksum == scene7_expected_checksum[frame_idx];
        if (frame_idx == 0) {
            for (int i = 0; i < SCENE7_COUNT; ++i) {
                correct = correct && stats[i].tested == scene7_tested[i] &&
                          stats[i].covered == scene7_covered[i];
                xil_printf("triangle=%d cycles=%d tested=%d covered=%d\r\n",
                           i, (int)triangle_cycles[i],
                           (int)stats[i].tested, (int)stats[i].covered);
            }
        }

        xil_printf("frame=%d buffer=%d clear_cycles=%d render_cycles=%d "
                   "render_us=%d.%c%c nonzero=%d checksum=0x%x "
                   "correctness=%s\r\n",
                   (int)frame_idx, back_buffer,
                   (int)clear_cycles, (int)cycles, (int)(cycles / 100),
                   '0' + (cycles % 100) / 10, '0' + cycles % 10,
                   (int)nonzero, (unsigned)checksum,
                   correct ? "PASS" : "FAIL");

        control |= CONTROL_READY;
        control ^= CONTROL_FRAME_DONE;
        XGpio_WriteReg(READY_BASE, XGPIO_DATA_OFFSET, control);
        uint32_t new_ack = swap_ack ^ STATUS_SWAP_ACK;
        wait_for_swap(STATUS_BASE, new_ack);
        swap_ack = new_ack;
        back_buffer ^= 1;
        frame_idx = (frame_idx + 1) % SCENE7_FRAME_COUNT;
    }
}
