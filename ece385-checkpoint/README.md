# ECE 385 first checkpoint

The new DDR triangle-stream CPU/hardware renderer is documented in
[DDR_RENDERING.md](DDR_RENDERING.md). It accepts full per-frame triangle lists,
shares the same packed double-buffer memory on both builds, and includes XSim
tests and Vivado/JTAG integration scripts. The instructions below describe the
preserved seven-triangle BRAM demo. The DDR builds now support BTN1/BTN2 video
selection on both boards; see the linked guide for rebuilding, `load_videos.tcl`,
and the `sim_videos.tcl` switching regression.

Run `python3 generate.py` after editing the six coordinates and RGB332 color in
`scene.txt`. Coordinates are signed 14-bit raw values with four fractional bits,
sign-extended to 16 bits. Pixels are sampled at their centers. Each rasterizer
accepts both windings and includes points on the triangle boundary.

Run `python3 test.py` with a C compiler, Icarus Verilog and Python 3. Nine
single-triangle cases are checked against an independent Python reference. The
default scene tests 42,716 pixels and covers 19,660 pixels. The RTL spends
42,717 clocks between accepting start and asserting done.

On this checkpoint1 branch, `generate.py` remains the original single-triangle
generator. Do not run it when using the tree scene; the seven-triangle sources
are `scene.svh` for hardware and `scene7.h` for MicroBlaze.

The checkpoint1 hardware animation can be tested with `python3 test_tree.py`.
This compiles `seven_triangle_tb.sv`, `scanout.sv`, the rasterizer, and the
double-buffered `gpu_framebuffer`. It checks each standalone rasterizer
invocation and then checks five displayed frames in the sequence 0, 1, 2, 3, 0.
The frames translate the tree by -24, -8, +8, and +24 pixels while keeping the
ground fixed. The test reports clear cycles, per-triangle tested/covered/write
counts, render cycles, display-wait cycles, buffer swaps, checksums, and frame
correctness. It also fails if the renderer writes the front buffer selected by
scanout. The same sources can be added to Vivado simulation with `tb` as the
simulation top; `$display` output appears in the XSim Tcl console. Render time
starts at the first clear write and ends at the final triangle write. The wait
for the HDMI frame boundary is reported separately and is not part of render
time.

The CPU-only seven-triangle test can be run with `python3 test_cpu.py`. It
compiles the real `raster.c` together with `cpu_benchmark.c`, so it does not
require Vivado or a Verilog simulator. It reports each triangle's bounding box,
tested pixels, covered pixels/writes, and elapsed time, followed by framebuffer
clear time, total CPU render time, a checksum, and correctness. Its timed
interval starts before the clear and ends after the final software rasterizer
write; HDMI and scanout are not involved.

The shared four-frame CPU animation can be checked with
`python3 test_cpu_animation.py`. It renders all four translated frames into
alternating host-side buffers and verifies each frame checksum and triangle
statistics.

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

Start with the course MicroBlaze UART project. Keep the CPU, AXI peripherals
and timer at 100 MHz, use little endian, and place the framebuffer in
uncacheable peripheral space. Add the same HDL and clock/HDMI IP, using
urbana_video and cpu_framebuffer as module references in the block design.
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

Build raster.c and microblaze_main.c with the Vitis standalone BSP and its
platform.c/platform.h at -O2. Include raster.h and scene7.h. Replace any
template main. Override FRAMEBUFFER_BASE, TIMER_BASE, READY_BASE, and
STATUS_BASE if the xparameters.h names differ. Program the FPGA and run the
ELF with the UART open. The CPU harness renders the same four translated
frames as the hardware scene and prints per-triangle tested/covered pixels,
clear cycles, total render cycles and microseconds, a framebuffer checksum,
and a correctness result. The timer starts before framebuffer clearing and
stops after the final triangle write; checksum calculation, vblank waiting,
buffer swapping, and UART output are outside the timed interval. At 100 MHz,
elapsed microseconds are cycles divided by 100.

Both board paths store two 320x240 RGB332 frames and display them at 2x scale.
The hardware render clock never writes the buffer selected by scanout. The
MicroBlaze writes the opposite buffer through AXI and waits for the same
frame-complete and swap-acknowledgment protocol. The hardware toggles cross
between render and pixel clock domains; the CPU observes the acknowledgment
through its AXI GPIO status input.
FPGA timing, physical HDMI output and MicroBlaze measurements require the lab
setup.
