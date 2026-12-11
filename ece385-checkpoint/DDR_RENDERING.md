# DDR triangle-stream rendering

The original `gpu_top` and four-frame tree demo still work. The new CPU and
hardware builds read complete triangle lists from the same binary asset in DDR.
Every frame is cleared and rasterized again, including when the animation loops.
The supplied 1,800-frame/1,000-record stress workload changes geometry, winding,
color and visibility. It is test content, not the authored Gojo/Sukuna animation.
Artist-authored triangle lists can replace it without changing the renderers.

## BTN1/BTN2 video selection

Both DDR board builds start with video 1. BTN1 selects video 1 and BTN2 selects
video 2; changing videos restarts at frame zero. Selecting the current video
does not restart it. Both/neither pressed retain the latched request. Inputs use
two synchronization registers and **no debounce logic**. BTN0 still resets the
whole design and restores video 1.

A request takes effect after the current frame's swap acknowledgment, before
the next render. The last complete image remains visible until the new video
has rendered a complete frame. No triangle or AXI transaction is interrupted.
Both videos loop without skipping frames or adding playback pacing: 3,600 frames
take approximately one minute only when rendering keeps up with 60 Hz scanout.
CPU playback can be slower. Both assets are required, with at most 1,000 triangle
records per frame (including inactive records).

For this update, rebuild **both** fresh Vivado projects, export their new XSAs,
and rebuild both Vitis applications. The scripts add BTN1/J1 and BTN2/G2
LVCMOS25 ports and selection GPIO at `0x40020000`. Bit zero is the requested
video (0 or 1); on the hardware board bit one is the active video. The CPU
tracks its active video in software. UART selection messages use video numbers
1 and 2. The hardware enable is explicitly sliced from control GPIO bit zero.
The FPGA part remains `xc7s50csga324-1IL`.

Run the small dual-video regression with `python test_video_switch.py`. It
compares CPU and hardware images for eleven displayed frames across startup,
looping, switches and restarts; exercises held, bouncing, simultaneous and
alternating requests; checks framebuffer ownership and active-slot AXI reads;
and tests loader rejection before downloading malformed assets.

For Vivado/XSim without Icarus, run:

```sh
python test_video_switch.py --fixture-only build/video_fixture
```

Then source `sim_videos.tcl` in a fresh Vivado session with no project open.
It registers the renderer, reader, framebuffer, scanout, `video_selector.v`,
`video_switch_tb.sv`, and `scene.svh`. It uses real 800×525 frame boundaries with
an accelerated simulation pixel clock. The small fixtures are tests, not the
authored 3,600-frame animation. `--cpu-only` runs CPU and mock-XSCT loader checks
without an RTL simulator.

## Build and test the asset

Run commands from this directory:

```sh
python build_scene_asset.py --workers 4
python test_scene_asset.py --cpu-only
python test_scene_asset.py --fixture-only build/fixture
```

The default asset is 28,828,816 bytes (including directory/header), stored in
`build/scene/scene_asset.bin`. Generating independent reference images and hashes
for 1.8 million triangles takes time; progress is printed every 100 frames.
Generated files are ignored by git. `scene_metrics.json` contains independent
tested/covered counts and image hashes for every frame. Small assets also get
raw reference image hex files. Metadata headers for C and SV are emitted.

To test RTL in Vivado, open a separate Vivado session and source `sim_ddr.tcl`.
It uses XSim and does not require Icarus. The launch script creates a unique
disk-backed project under
`build/xsim_ddr_*`, checks all three fixture files and source dependencies before
creating the project, quotes simulator paths, and disables all-signal waveform
logging. Close any existing project before sourcing it. Use only the four-frame
fixture in `build/fixture`, not the full asset in `build/scene`.
`python test_sim_ddr_script.py` checks launch-script control flow using Tcl stubs;
it does not validate Vivado commands or XSim's command-line parsing.

The test uses actual 800x525 frame
boundaries with independent render/pixel clocks (100 MHz render, accelerated
71.4 MHz simulation scanout), and checks the real packed
framebuffer memory and its scanout read port. Typical output includes:

```text
DDR frame=0 triangles=12 clear_writes=76800 tested=836 covered=304 writes=304 ...
DISPLAY frame=0 checksum=40ec5276 nonzero=304 PASS
five displayed frames and loop reuse PASS
```

With Icarus installed, `python test_scene_asset.py` additionally runs reset during
rendering and seven fault cases: header, bounds, coordinates, AXI response,
early RLAST, timeout and unsupported flags. `--cpu-only` performs complete pixel
and statistic comparisons, repeated buffer reuse and malformed-asset tests.
The existing `test.py`, `test_cpu.py` and `test_cpu_animation.py` are retained.
`python test_scene_asset.py --stress` runs 1,000-record RTL frames and crosses
4 KiB address boundaries. The legacy `test_tree.py` uses a test-only behavioral
XPM model under Icarus; Vivado continues using the actual XPM library. Never add
`sim/xpm_memory_sdpram_model.sv` to a Vivado project.

For the full host benchmark:

```sh
cc -std=c11 -O2 scene_asset_benchmark.c scene_asset.c raster.c -o build/scene_benchmark
build/scene_benchmark build/scene/scene_asset.bin
python test_scene_asset.py --asset-dir build/scene
```

Host nanoseconds are not MicroBlaze measurements. Only board UART measurements
represent software performance on the FPGA.
`python check_board_tools.py` checks board application syntax using declaration
stubs and Tcl lexical completeness; it does not replace a real Vitis/Vivado build.

## Asset format and memory map

All fields are little endian, and all structures occupy multiples of 16 bytes.
No native C struct is used as a disk format. Coordinates have four fractional
bits and must be sign-extended signed 14-bit raw values, -8192 through 8191.
This preserves the existing 32-bit edge arithmetic without overflow.

| Item | Layout |
|---|---|
| Header, 16 bytes | u32 magic `0x31525453`, frame count, total bytes, directory offset `16` |
| Directory entry, 16 bytes/frame | u32 triangle byte offset, record count, image checksum, nonzero count |
| Triangle, 16 bytes | six i16 values x0/y0/x1/y1/x2/y2, u8 RGB332, u8 active flag, u16 zero |

Only flag bit zero is defined. Inactive records are decoded but not rasterized.
Empty frames clear to black. Both windings, offscreen triangles and degenerates
are supported. The generic format supports 65,536 frames, 4,096 records/frame,
and a 64 MiB asset; these dual-video board builds enforce 1,000 records/frame
and the smaller per-slot capacities below.
Header, frame ranges, record flags and coordinate limits are checked on both
paths. A failure stops publishing new frames and requires whole-design reset.

The generator accepts `--input animation.json`, an array of frames containing
records `[x0,y0,x1,y1,x2,y2,color,active]` in raw fixed-point units. Triangle order
is painter's order; later writes replace earlier colors. There is no depth buffer,
texture sampling or alpha blending.

| Address range | Use |
|---|---|
| `0x80000000..0x81ffffff` | application/code/heap if not using local BRAM |
| `0x82000000..0x83ffffff` | video 1, 32 MiB slot |
| `0x84000000..0x87ffffef` | video 2, 64 MiB minus 16 bytes |
| `0x87fffff0..0x87ffffff` | reserved JTAG DDR scratch test |
| `0xc0000000..0xc003ffff` | CPU framebuffer AXI window; only first 153,600 bytes are pixels |
| `0x40000000` | control GPIO |
| `0x40010000` | CPU swap-status or hardware metrics GPIO |
| `0x40020000` | requested video; hardware also exposes active video |
| `0x41c00000` | CPU AXI timer |

Constrain the Vitis linker memory region so application sections, stack and heap
never overlap the scene or scratch regions. The asset is data in DDR; neither
renderer needs a runtime filesystem. DDR contents must be reloaded after power
loss or FPGA reprogramming.
For DDR-linked applications set the linker region origin to `0x80000000` and
length to `0x02000000`; verify all code, stack and heap fit below `0x82000000`.
Do not leave the linker region spanning the complete 128 MiB DDR.

## Vivado board builds

The board has 128 MiB DDR3. The manufacturer provides an example with MIG,
MicroBlaze, SmartConnect and UART:

- [Urbana reference manual, DDR section](https://www.realdigital.org/doc/496fed57c6b275735fe24c85de5718c2)
- [Official DDR Tcl](https://www.realdigital.org/downloads/45eb12d2b629dc443b954667cae7b9b3.txt)
- [Official pin constraints](https://www.realdigital.org/downloads/1f07b1146ec59e165634a5b6c782a17d.txt)

Run `python prepare_urbana_ddr.py` to download that example into `build/vendor`.
The download is preserved unmodified and its SHA-256 is recorded. The integration
script adapts its 2022.1 version guard, IP versions, and FPGA target to
`xc7s50csga324-1IL`; it does not change the vendor MIG pin/timing/voltage
configuration. Plain Verilog boundaries in `bd_wrappers.v` expose the existing
SystemVerilog modules to the block design without changing their logic. This is not
a guarantee that every IP parameter migrates successfully in Vivado 2025.2.

Create **two separate fresh projects**, each targeting `xc7s50csga324-1IL`:

1. Import the already working `hdmi_tx_0.xci` and its IP repository. Its ports must
   match `urbana_video` (4-bit RGB). Do not import the old board top constraints.
2. In the Tcl console set `renderer_kind` to `hardware` or `cpu`, then source
   `create_ddr_design.tcl` using its absolute path. The script adds the video
   clock wizard, renderer/CPU framebuffer, control GPIO and CPU timer/status.
3. The new top is **`bd_wrapper`**, generated from block design `bd`. The DDR
   top has DDR/UART ports as well as HDMI; the old `gpu_top` remains the BRAM demo.
4. Validate the design, run synthesis/implementation, inspect BRAM/LUT utilization
   and timing, then export the XSA with bitstream. Verify DDR calibration and the
   Vitis memory-test application before attempting animation. Run the memory test
   before loading the asset, because it overwrites DDR.

The integration script and physical DDR bring-up require Vivado and a board;
they have not been validated by an implementation run in this workspace.

Hardware data path: SmartConnect converts the 32-bit read-only AXI master to the
vendor MIG's 64-bit bus and handles the 100 MHz/render to MIG clock crossing.
The reader issues aligned four-beat INCR bursts, holds each complete 16-byte
record until accepted, and allows one outstanding read. It has a one-million
cycle no-progress timeout. This first implementation has one record of buffering
and no fetch/render overlap; all fetch stalls are included in render timing.
Reset the complete AXI subsystem after an AXI fault/timeout; do not reset only
the master while a transaction may still be outstanding.

Both new builds instantiate the **same `cpu_framebuffer` packed BRAM module**.
Its physical storage is split into 38 banks of 1,024 32-bit words to avoid
rounding the entire inferred array to 65,536 words. The final bank's unused
512 words are not addressable. The target is 38 RAMB36 blocks, subject to
confirmation in Vivado's synthesis utilization report. CPU byte enables,
read-first behavior, and one-cycle CPU/scanout reads are unchanged.
`packed_framebuffer_tb.sv` checks every logical word and scanout pixel, byte
enables, bank boundaries, disabled-port behavior, and out-of-range CPU accesses;
it is included in `test_scene_asset.py` RTL runs.
The hardware renderer drives its byte-write port directly; MicroBlaze drives it
through AXI BRAM Controller. Only one 153,600-byte double-buffer allocation is
present per board. HDMI selects the front bank, and both renderers begin with
back bank one. A two-flop synchronizer brings swap acknowledgment into the CPU
GPIO clock domain. New HDL comments are lowercase.
Scanout stays black until the first completed bank is actually selected, even
if ready and completion arrive in different synchronization cycles.

## Vitis and JTAG loading

Use the standalone BSP and build `microblaze_ddr_main.c`, `scene_asset.c`,
`raster.c`, and the BSP's `platform.c` with `-O2`; include `scene_asset.h`,
`raster.h`, and `scene.h`. Exclude the old `microblaze_main.c` from this app.

- CPU build: no extra define. It renders every frame and reports UART metrics.
- Hardware loader build: define `DDR_HW_LOADER`. It checks both assets and
  enables the hardware reader. It never computes pixel coverage.

Override `CONTROL_BASE`, `STATUS_BASE`, `VIDEO_STATUS_BASE`, `TIMER_BASE` and `FRAMEBUFFER_BASE` if
your BSP generates different names. `RENDER_CLOCK_HZ` defaults to 100,000,000.
Data cache is disabled for a reproducible baseline and JTAG asset visibility;
instruction caching may remain enabled. Record compiler/cache configuration in
performance reports. A data synchronization barrier drains CPU writes before
stopping the render timer. The CPU extends the 32-bit timer by sampling after each
triangle and during display waits; each individual operation must finish within
one timer wrap (about 42.95 seconds at 100 MHz).

Program the bitstream, reset the whole design, and select the intended board's
MicroBlaze target in XSDB. Do not automatically select a target when both boards
are connected. Set absolute paths and load both videos once:

```tcl
set video1_file {C:/path/to/build/scene/scene_asset.bin}
set video2_file {C:/path/to/build/video2/scene_asset.bin}
set application_elf {C:/path/to/application.elf}
source {C:/path/to/ece385-checkpoint/load_videos.tcl}
```

The existing video 1 binary can be reused. Generate video 2 from the supplied
triangle animation with:

```sh
python build_scene_asset.py --input animation.json --workers 4 --output build/video2
```

The loader validates both headers, directory bounds, slot capacities and record
limits before downloading. It checks DDR through the reserved scratch word,
loads the ELF and both binaries, verifies both complete headers, then runs the
application. The
hardware enable remains zero until the loader executes. Always reset the whole
design before restarting an app so CPU and scanout buffer ownership agree.
The loader accepts decimal or hexadecimal `mrd -value` output. After loading,
switch with BTN1/BTN2 without reset or another download. `load_scene.tcl` remains
available for older single-asset builds; it is insufficient for these new apps.

## Timing interpretation

Each frame's render measurement includes clear, directory/record fetches,
decoding/validation, rasterizer setup, candidate tests, writes, and completion
control overhead. Initial header/setup and JTAG transfer are excluded. Hardware
cycles are counted from the first clear cycle through completion notification;
the final few controller cycles are included. CPU timing stops after processing
the final record. No pre-rendered pixels are read from DDR.

Checksum computation, UART and display waiting are outside the CPU render timer.
Validation runs before publishing a CPU frame; a mismatch stops playback. CPU
`display_wait_cycles` starts at publication and includes GPIO/CDC overhead. RTL
simulation reports completion-to-swap wait separately, and the hardware counter
includes acknowledgment synchronization latency. The hardware loader reads
completed-frame metrics through the status GPIO and prints them through the
MicroBlaze UART. Control GPIO bits 3:1 select the metric; status bit 31 is the
frame-done toggle and bits 30:0 carry the selected value.

`render_fps_milli` is a throughput estimate from render time, not observed monitor
FPS. Two buffers plus one acknowledgment per displayed frame limit presentation
to the HDMI refresh rate. Both boards advance by one scene frame after each swap,
skip no frames, and repeat the last image if rendering is slow. The 1,800-frame
asset represents 60 seconds at 30 fps; unpaced playback can finish sooner on a
fast renderer or take longer on the CPU. There is no 30 fps guarantee.
