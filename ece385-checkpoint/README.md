# ECE 385 Final Project

This project is a triangle-stream video renderer for the Real Digital Urbana
board. It supports two rendering paths:

- A hardware path that reads triangle records from DDR through AXI and
  rasterizes them in RTL
- A MicroBlaze path that reads the same asset format from DDR and rasterizes
  frames in software

Both paths use the same 320x240 RGB332 framebuffer format, the same front-buffer
and back-buffer ownership rules, and the same HDMI scanout logic. The DDR design
also supports two independent video assets selected with BTN1 and BTN2.

The original four-frame BRAM tree demo is preserved as a smaller standalone
hardware path. It provides a simple way to test the rasterizer and HDMI output
without loading assets into DDR.

## System architecture

The main data paths are:

```text
DDR asset
   |
   +--> AXI scene reader --> scene stream renderer --> rasterizer --+
   |                                                               |
   +--> MicroBlaze software rasterizer --> AXI BRAM controller -----+--> packed
                                                                    framebuffer
                                                                         |
                                                        scanout --> HDMI
```

The hardware and CPU renderers are separate board configurations. They share
the asset format, rasterization rules, framebuffer module, scanout protocol,
and verification models. Only one renderer writes a framebuffer in a given
configuration.

### Hardware DDR renderer

`ddr_gpu_framebuffer.sv` connects the DDR reader, stream renderer, rasterizer,
and packed framebuffer. The control flow for one frame is:

1. Read and validate the asset header
2. Clear the selected back buffer to black
3. Read the directory entry for the current frame
4. Fetch each 16-byte triangle record with AXI
5. Launch the rasterizer for active records
6. Publish frame statistics and toggle the frame-done signal
7. Wait for the scanout swap acknowledgment
8. Move to the next frame or restart at frame zero

`scene_stream_renderer.sv` owns this state machine. It checks the magic value,
frame count, asset size, directory offsets, triangle count, coordinate range,
active flag, reserved record bits, and expected nonzero-pixel count bounds
before a frame is published. Invalid data stops the renderer and requires a
full reset.

`axi_scene_reader.sv` reads one 16-byte record at a time as an aligned four-beat
AXI read. It accepts one outstanding read, holds a complete record until the
renderer accepts it, checks `RRESP` and `RLAST`, and enters an error state if
the address or data channel makes no progress for one million cycles.

### Triangle rasterizer

`rasterizer.sv` accepts one fixed-point triangle and walks its clipped bounding
box one pixel candidate per clock. Coordinates use four fractional bits, so a
pixel center is represented as `16*x + 8`. The rasterizer:

- Uses signed 32-bit edge values and increments
- Supports both clockwise and counterclockwise winding
- Clips the candidate box to 320x240
- Skips degenerate and fully off-screen triangles
- Writes RGB332 pixels only when all three edge tests pass
- Reports candidate pixels and covered pixels for frame statistics

Triangle order is painter's order. A later triangle can replace a pixel written
by an earlier triangle. There is no depth buffer, texture sampler, alpha blend,
or pre-rendered pixel store in DDR.

### CPU renderer

`microblaze_ddr_main.c` is built in two modes:

- Normal CPU mode clears and renders each frame in software
- `DDR_HW_LOADER` mode loads and validates both assets, enables the hardware
  renderer, and reports hardware statistics through the UART

The C implementation in `scene_asset.c` is shared by the host tests and the
MicroBlaze application. It reads little-endian fields directly from DDR,
validates frame ranges and records, and avoids copying a complete asset or
frame into a temporary buffer.

In CPU mode, MicroBlaze writes the back buffer through the AXI BRAM Controller,
uses a data synchronization barrier, checks the frame checksum and nonzero
count, publishes the buffer selection, and waits for the scanout acknowledgment
before continuing. A video request changes the active video only after the
current frame has completed its swap; a video change starts at frame zero.

## Framebuffers and display

The display resolution is 640x480 active pixels inside an 800x525 timing frame.
Each source pixel is RGB332 and is displayed at 2x scale in both directions.

There are two framebuffers:

- The front buffer is selected by scanout and is never written by the renderer
- The back buffer is cleared and rendered while the front buffer is displayed

The GPU BRAM path uses two Xilinx XPM simple-dual-port block memories. The DDR
and CPU paths use `cpu_framebuffer`, which packs four 8-bit pixels into each
32-bit word and stores the two buffers in 38 banks of 1,024 words. The CPU side
uses byte enables and read-first behavior. The scanout side performs a separate
one-cycle read on the pixel clock.

`urbana_video` creates the render and pixel clocks through the Vivado clock
wizard, generates HDMI timing, and converts RGB332 pixels to the HDMI output.
Reset is held until the clock wizard is locked and is released separately in
the render and pixel clock domains.

The swap protocol uses toggle signals rather than pulses:

1. The renderer finishes a complete back-buffer frame and toggles
   `frame_done_toggle`
2. Scanout synchronizes the ready and completion toggles
3. At the end of an 800x525 frame, scanout selects the new buffer and toggles
   `swap_ack_toggle`
4. The renderer synchronizes the acknowledgment and begins the next frame

This keeps buffer ownership safe across clock domains and prevents visible
tearing. The first completed frame remains black until scanout receives both
the ready indication and the frame-complete event.

## Video selection

`video_selector.sv` synchronizes BTN1 and BTN2 into the render clock domain with
two registers. BTN1 requests video 1 and BTN2 requests video 2. If neither or
both buttons are pressed, the previous request is retained. There is no debounce
logic in the HDL.

The selected video is latched by the renderer only after the current frame has
been displayed and acknowledged. No AXI transaction or rasterizer operation is
interrupted. The previous complete image remains visible while the new video
renders its first frame.

The CPU application reads the requested video from the video-status GPIO and
applies the same frame-zero restart policy in software. The hardware loader
reports requested and active video numbers through the UART.

## Asset format

Assets are produced by `build_scene_asset.py`. All fields are little endian and
the file does not use native C structs.

### Header

The first 16 bytes contain:

| Offset | Size | Field |
|---:|---:|---|
| 0 | 4 | Magic `0x31525453` |
| 4 | 4 | Frame count |
| 8 | 4 | Total asset size in bytes |
| 12 | 4 | Directory offset, always 16 |

### Frame directory

Each frame has one 16-byte directory entry:

| Offset | Size | Field |
|---:|---:|---|
| 0 | 4 | Triangle-record byte offset |
| 4 | 4 | Number of records |
| 8 | 4 | Expected RGB332 checksum |
| 12 | 4 | Expected nonzero-pixel count |

### Triangle record

Each triangle record is 16 bytes:

| Offset | Size | Field |
|---:|---:|---|
| 0 | 2 | `x0`, signed fixed-point coordinate |
| 2 | 2 | `y0`, signed fixed-point coordinate |
| 4 | 2 | `x1` |
| 6 | 2 | `y1` |
| 8 | 2 | `x2` |
| 10 | 2 | `y2` |
| 12 | 1 | RGB332 color |
| 13 | 1 | Active flag, bit zero |
| 14 | 2 | Reserved, must be zero |

Coordinates have four fractional bits and are limited to signed 14-bit raw
values from `-8192` through `8191`. The generic format allows 65,536 frames,
4,096 records per frame, and a 64 MiB asset. The board loader limits each video
to 1,000 records per frame.

The generator also creates reference frame images, checksums, statistics, C
metadata, SystemVerilog metadata, and word-addressed hex files for simulation.
The default generated workload contains 1,800 frames and 1,000 records per
frame. The workload is synthetic stress content used to exercise geometry,
winding, color, visibility, and address-boundary cases.

## Memory map

The DDR design uses the following regions:

| Address range | Use |
|---|---|
| `0x80000000..0x81ffffff` | Application code, stack, and heap when DDR-linked |
| `0x82000000..0x83ffffff` | Video 1, 32 MiB slot |
| `0x84000000..0x87ffffef` | Video 2, 64 MiB minus 16 bytes |
| `0x87fffff0..0x87ffffff` | Reserved DDR scratch test |
| `0xc0000000..0xc003ffff` | CPU framebuffer AXI window |
| `0x40000000` | Control GPIO |
| `0x40010000` | CPU swap status or hardware metrics GPIO |
| `0x40020000` | Requested and active video status GPIO |
| `0x41c00000` | AXI timer |

Only the first 153,600 bytes of the CPU framebuffer window hold the two
320x240 RGB332 buffers. Keep the linker region below `0x82000000` when an
application is linked into DDR. Code, stack, and heap must not overlap either
video slot or the scratch address.

## Board integration

The target device is `xc7s50csga324-1IL`. The supplied block design and wrapper
files integrate MicroBlaze, local memory, AXI GPIO, AXI BRAM Controller, AXI
Timer, UART, SmartConnect, MIG DDR3, and the renderer module references.

Important integration files:

- `mb_block.bd` — Vivado block design
- `mb_block_wrapper.v` — generated top-level block-design wrapper
- `bd_wrappers.v` — plain Verilog boundaries for the SystemVerilog modules
- `urbana.sv` — clock, reset, scanout, and HDMI top-level logic
- `urbana.xdc` — BRAM-demo clock and HDMI constraints
- `ddr_video.xdc` — DDR-build HDMI and button constraints
- `prepare_urbana_ddr.py` — downloads the official DDR example into
  `build/vendor` and records its hash

Build two fresh Vivado/Vitis configurations when using the board:

1. CPU configuration: MicroBlaze renders frames and writes the packed
   framebuffer through AXI BRAM Controller
2. Hardware configuration: the DDR AXI reader and RTL renderer produce frames
   while the MicroBlaze application runs in `DDR_HW_LOADER` mode

Use the supplied HDMI transmitter IP and the clock wizard from the course
design. Validate the block design, run synthesis and implementation, inspect
timing and BRAM utilization, and export an XSA with the bitstream. The DDR
configuration also requires a working MIG calibration path and a Vitis BSP.

The loader performs these steps before starting the application:

1. Validate both asset files locally
2. Check the reserved DDR scratch word
3. Download the ELF and both assets
4. Read back all asset header words
5. Start the processor with video 1 selected

Use absolute paths when sourcing `load_videos.tcl`:

```tcl
set video1_file {C:/path/to/build/scene/scene_asset.bin}
set video2_file {C:/path/to/build/video2/scene_asset.bin}
set application_elf {C:/path/to/application.elf}
source {C:/path/to/ece385-checkpoint/load_videos.tcl}
```

Reset the complete design before restarting an application so the CPU, renderer,
and scanout agree about which buffer is visible.

## Building and testing on a host

Run commands from `ece385-checkpoint`.

### Generate an asset

```sh
python3 build_scene_asset.py --workers 4
```

To generate an asset from authored records:

```sh
python3 build_scene_asset.py \
  --input animation.json \
  --output build/video2 \
  --workers 4
```

The JSON input is an array of frames. Each record is:
`[x0,y0,x1,y1,x2,y2,color,active]` using raw fixed-point coordinates.

### Run the regressions

```sh
# C and standalone RTL rasterizer cases
python3 test.py

# CPU asset, checksum, malformed-input, and benchmark checks
python3 test_scene_asset.py --cpu-only

# Full DDR RTL regression with Icarus
python3 test_scene_asset.py

# 1,000-record stress frames and 4 KiB AXI-boundary coverage
python3 test_scene_asset.py --stress

# Validate an existing generated asset and all of its frame metrics
python3 test_scene_asset.py --asset-dir build/scene

# CPU and loader checks for video switching
python3 test_video_switch.py --cpu-only

# Full dual-video RTL regression
python3 test_video_switch.py
```

The full regressions cover rasterization, both triangle windings, clipping,
degenerate triangles, empty frames, framebuffer byte enables, bank boundaries,
scanout reads, reset during rendering, AXI response errors, early `RLAST`,
timeouts, unsupported record flags, video restarts, simultaneous button input,
active-slot reads, and buffer ownership.

### Vivado/XSim fixture flow

Generate small fixtures first:

```sh
python3 test_scene_asset.py --fixture-only build/fixture
python3 test_video_switch.py --fixture-only build/video_fixture
```

In a fresh Vivado session with no project open, source either script:

```tcl
source sim_ddr.tcl
source sim_videos.tcl
```

The scripts validate fixture sizes and source dependencies, create a unique
simulation project, set the include paths and testbench plusargs, and disable
all-signal waveform logging. `sim/xpm_memory_sdpram_model.sv` is only for the
legacy Icarus BRAM regression and must not be added to a Vivado project.

### Host benchmark

```sh
cc -std=c11 -O2 scene_asset_benchmark.c scene_asset.c raster.c \
  -o build/scene_benchmark
build/scene_benchmark build/scene/scene_asset.bin
python3 test_scene_asset.py --asset-dir build/scene
```

Host timing does not represent MicroBlaze timing. Board performance is measured
from the UART metrics produced by the application.

## Project files

| File | Purpose |
|---|---|
| `rasterizer.sv` | Fixed-point RTL triangle rasterizer |
| `scene_stream_renderer.sv` | DDR asset validation and render state machine |
| `axi_scene_reader.sv` | Four-beat AXI record reader |
| `ddr_gpu_framebuffer.sv` | Hardware renderer and packed framebuffer connection |
| `framebuffer.sv` | GPU framebuffer and CPU packed framebuffer modules |
| `scanout.sv` | 800x525 timing, 2x pixel addressing, and buffer swaps |
| `video_selector.sv` | BTN1/BTN2 synchronization and request latch |
| `urbana.sv` | Clock, reset, HDMI, and legacy `gpu_top` integration |
| `scene_asset.c/.h` | Shared asset parser, playback logic, and checksums |
| `microblaze_ddr_main.c` | CPU renderer and hardware-loader application |
| `build_scene_asset.py` | Asset generator and independent reference model |
| `test.py` | Standalone C and RTL rasterizer regression |
| `test_scene_asset.py` | CPU, DDR, framebuffer, fault, and stress regression |
| `test_video_switch.py` | Dual-video CPU, loader, and RTL regression |
| `load_videos.tcl` | Validating XSDB/XSCT loader for the two assets |

## Known hardware requirements

Hardware execution requires the Urbana board, Vivado with the course HDMI and
clock IP, the supplied DDR/MIG block design, and a Vitis standalone BSP. Host
tests do not require the board. The design has no button debounce, uses DDR
contents loaded after programming, and does not guarantee 30 fps when the CPU
or hardware renderer cannot finish a frame before the next display swap.
