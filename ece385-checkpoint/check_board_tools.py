"""syntax-check both board apps with declarations only; this is not a BSP build."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent


def main():
    headers = {
        'platform.h': 'void init_platform(void);',
        'xgpio_l.h': '''#include <stdint.h>
#define XGPIO_DATA_OFFSET 0
#define XGPIO_TRI_OFFSET 4
void XGpio_WriteReg(uintptr_t, unsigned, uint32_t);
uint32_t XGpio_ReadReg(uintptr_t, unsigned);''',
        'xil_cache.h': 'void Xil_DCacheDisable(void);',
        'xil_io.h': '#define DATA_SYNC ((void)0)',
        'xil_printf.h': 'void xil_printf(const char *, ...);',
        'xparameters.h': '''#define XPAR_AXI_BRAM_CTRL_0_S_AXI_BASEADDR 0xc0000000u
#define XPAR_AXI_TIMER_0_BASEADDR 0x41c00000u
#define XPAR_AXI_GPIO_0_BASEADDR 0x40000000u
#define XPAR_AXI_GPIO_1_BASEADDR 0x40010000u''',
        'xtmrctr_l.h': '''#include <stdint.h>
#define XTC_CSR_ENABLE_TMR_MASK 128
#define XTC_CSR_AUTO_RELOAD_MASK 16
void XTmrCtr_SetControlStatusReg(uintptr_t, unsigned, uint32_t);
void XTmrCtr_SetLoadReg(uintptr_t, unsigned, uint32_t);
void XTmrCtr_LoadTimerCounterReg(uintptr_t, unsigned);
uint32_t XTmrCtr_GetTimerCounterReg(uintptr_t, unsigned);''',
    }
    with tempfile.TemporaryDirectory() as work:
        for name, source in headers.items():
            (Path(work)/name).write_text('#pragma once\n'+source+'\n')
        for defines in ([], ['-DDDR_HW_LOADER']):
            if defines:
                # the hardware loader's bsp has no timer peripheral/driver.
                (Path(work)/'xtmrctr_l.h').unlink()
            subprocess.run(['cc','-std=c11','-Wall','-Wextra','-Werror','-fsyntax-only',
                            '-I',work,*defines,'microblaze_ddr_main.c'],cwd=ROOT,check=True)
    print('cpu and loader app syntax PASS (declaration stubs; real Vitis build still required)')
    subprocess.run(['tclsh'],input='''
foreach filename {create_ddr_design.tcl sim_ddr.tcl sim_videos.tcl load_scene.tcl load_videos.tcl} {
    set handle [open $filename r]
    set script [read $handle]
    close $handle
    if {![info complete $script]} { error "incomplete script: $filename" }
}
puts "tcl lexical completeness PASS (not a Vivado API validation)"
''',text=True,cwd=ROOT,check=True)


if __name__ == '__main__':
    main()
