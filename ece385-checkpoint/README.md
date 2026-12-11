# ECE 385 first checkpoint

The new DDR triangle-stream CPU/hardware renderer is documented in
[DDR_RENDERING.md](DDR_RENDERING.md). It accepts full per-frame triangle lists,
shares the same packed double-buffer memory on both builds, and includes XSim
tests and Vivado/JTAG integration scripts. The instructions below describe the
preserved seven-triangle BRAM demo. The DDR builds now support BTN1/BTN2 video
selection on both boards; see the linked guide for rebuilding, `load_videos.tcl`,
and the `sim_videos.tcl` switching regression.

Run `python3 test.py` with a C compiler, Icarus Verilog and Python 3. It checks
the software and RTL rasterizer against independent pixel references, including
both windings, clipping, degenerates, and fixed-point edge cases.

The current CPU/DDR path is tested with `python3 test_scene_asset.py --cpu-only`.
It renders complete scene assets in software, checks every framebuffer pixel and
statistics, and verifies malformed assets are rejected. The full RTL regression
also checks the DDR reader, double-buffered framebuffer, scanout, reset handling,
AXI faults, and the 1,000-triangle stress case.

The dual-video path is tested with `python3 test_video_switch.py`. It checks
BTN1/BTN2 selection, frame-zero restart, held and simultaneous requests, active
DDR-slot reads, buffer ownership, and complete displayed images. Use
`python3 test_video_switch.py --cpu-only` when only the host CPU checks are
available.

## GPU board

In Vivado, target xc7s50csga324-1 and add rasterizer.sv, framebuffer.sv,
scanout.sv, urbana.sv, and scene.svh. Set the include directory to the project
source directory and the top to gpu_top. Add urbana.xdc. Reuse the ECE 385
clk_wiz_0 and hdmi_tx_0 (4-bit color, active-high reset) module IP. Configure
the wizard for 100 MHz input and 25.2/126 MHz output, or the course 25/125 MHz
pair. The first output is the pixel clock. The hardware renderer now keeps two
framebuffers, renders the next translated tree into the back buffer, and swaps
buffers only at an HDMI frame boundary. Check implementation timing and program
the board. The framebuffer uses two Vivado XPM simple-dual-port memories with
the block-memory primitive selected explicitly, so the two 320x240 buffers map
to BRAM rather than distributed LUT RAM. The monitor should show the four-frame
tree translation after reset.

## MicroBlaze board

Start with the supplied CPU block design. Keep the CPU, AXI peripherals and
timer at 100 MHz, use little endian, and place the framebuffer in uncacheable
peripheral space. The block design uses urbana_video and cpu_framebuffer as
module references.
Wire the video module to the board clock, active-high button reset and HDMI.
Wire pixel_clk, scan_addr, scan_buffer_select, and scan_pixel between the
video and framebuffer modules. The cpu framebuffer contains two packed
320x240 buffers, so its bram_addr port is 18 bits and the AXI BRAM Controller
must use a 256 KiB aligned address window.

Use one AXI GPIO output for the cpu control bits and one AXI GPIO input for
scanout status. Control bit 0 is ready and control bit 1 is
frame_done_toggle. Status bit 0 is swap_ack_toggle. The MicroBlaze renders
into buffer one first, waits for the vblank swap acknowledgment, and then
alternates buffers. The cpu and hardware paths therefore use the same
front-buffer/back-buffer protocol.
The video module's render_reset output may be left open.

Add a 32-bit AXI BRAM Controller with ECC disabled and a 256 KiB aligned
address window. Wire native clock, enable, byte address (bits 17:0), byte
enables, write data and read data to the cpu_framebuffer bram_* ports. Add an
AXI Timer and connect the BRAM controller, both GPIOs, and the timer to the
processor data interconnect and reset controller. Merge the HDMI pin
constraints into the existing XDC, preserving its UART/reset circuitry.
Validate, build, and export the XSA including bitstream.

Build `microblaze_ddr_main.c`, `scene_asset.c`, and `raster.c` with the Vitis
standalone BSP and its platform files at `-O2`. Include `raster.h`,
`scene.h`, and `scene_asset.h`. Do not define `DDR_HW_LOADER` for the CPU
application. Program the FPGA and run the ELF with the UART open. The CPU
renders each asset frame in software and reports tested/covered pixels, clear
cycles, render cycles and microseconds, framebuffer checksums, and correctness.

Both board paths store two 320x240 RGB332 frames and display them at 2x scale.
The hardware render clock never writes the buffer selected by scanout. The
MicroBlaze writes the opposite buffer through AXI and waits for the same
frame-complete and swap-acknowledgment protocol. The hardware toggles cross
between render and pixel clock domains; the CPU observes the acknowledgment
through its AXI GPIO status input.
FPGA timing, physical HDMI output and MicroBlaze measurements require the lab
setup.
