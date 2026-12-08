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
    volatile uint8_t *framebuffer = (volatile uint8_t *)(uintptr_t)FRAMEBUFFER_BASE;

    XTmrCtr_SetControlStatusReg(TIMER_BASE, 0, 0);
    XTmrCtr_SetLoadReg(TIMER_BASE, 0, 0);
    XTmrCtr_LoadTimerCounterReg(TIMER_BASE, 0);
    XTmrCtr_SetControlStatusReg(TIMER_BASE, 0, XTC_CSR_ENABLE_TMR_MASK);
    uint32_t before = XTmrCtr_GetTimerCounterReg(TIMER_BASE, 0);

    for (int i = 0; i < PIXELS; ++i)
        framebuffer[i] = 0;
    uint32_t clear_cycles = XTmrCtr_GetTimerCounterReg(TIMER_BASE, 0) - before;

    Stats stats[SCENE7_COUNT];
    uint32_t triangle_cycles[SCENE7_COUNT];
    for (int i = 0; i < SCENE7_COUNT; ++i) {
        uint32_t triangle_before = XTmrCtr_GetTimerCounterReg(TIMER_BASE, 0);
        Triangle triangle = scene7[i];
        stats[i] = rasterize(&triangle, framebuffer);
        triangle_cycles[i] = XTmrCtr_GetTimerCounterReg(TIMER_BASE, 0) - triangle_before;
    }
    uint32_t cycles = XTmrCtr_GetTimerCounterReg(TIMER_BASE, 0) - before;
    uint32_t nonzero;
    uint32_t checksum = framebuffer_checksum(framebuffer, &nonzero);

    int correct = nonzero == SCENE7_EXPECTED_NONZERO &&
                  checksum == SCENE7_EXPECTED_CHECKSUM;
    for (int i = 0; i < SCENE7_COUNT; ++i) {
        correct = correct && stats[i].tested == scene7_tested[i] &&
                  stats[i].covered == scene7_covered[i];
        xil_printf("triangle=%d cycles=%d tested=%d covered=%d\r\n",
                   i, (int)triangle_cycles[i], (int)stats[i].tested,
                   (int)stats[i].covered);
    }

    xil_printf("clear_cycles=%d clear_bytes=%d\r\n",
               (int)clear_cycles, PIXELS);
    xil_printf("render_cycles=%d render_us=%d.%c%c\r\n",
               (int)cycles, (int)(cycles / 100),
               '0' + (cycles % 100) / 10, '0' + cycles % 10);
    xil_printf("nonzero=%d checksum=0x%x expected_nonzero=%d expected_checksum=0x%x\r\n",
               (int)nonzero, (unsigned)checksum, SCENE7_EXPECTED_NONZERO,
               (unsigned)SCENE7_EXPECTED_CHECKSUM);
    xil_printf("correctness=%s\r\n", correct ? "PASS" : "FAIL");

    XGpio_WriteReg(READY_BASE, XGPIO_DATA_OFFSET, 1);
    for (;;) {}
}
