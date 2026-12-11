"""generate explicit per-frame triangle lists, with an independent pixel reference."""
import argparse
import json
from pathlib import Path
import struct
from concurrent.futures import ProcessPoolExecutor

MAGIC = 0x31525453


def stress_frame(frame, count):
    # each record changes independently; objects enter, leave, deform and recolor.
    records = []
    for i in range(count):
        x = ((i * 37 + frame * (1 + i % 3)) % 380) - 30
        y = ((i * 23 + frame * (1 + i % 2)) % 290) - 25
        w = 3 + (i + frame // 8) % 11
        h = 3 + (i * 3 + frame // 5) % 13
        coords = [x*16, y*16, (x+w)*16, (y+2)*16,
                  (x+w//2)*16, (y+h)*16]
        if i & 1:
            coords[2:4], coords[4:6] = coords[4:6], coords[2:4]
        records.append(coords + [1 + (i*7 + frame//4) % 255,
                                  int((i + frame//10) % 13 != 0)])
    return records


def reference(records):
    pixels = bytearray(320*240)
    tested = covered = 0
    for rec in records:
        x0, y0, x1, y1, x2, y2, color, active = rec
        def edge(ax, ay, bx, by, x, y):
            return (bx-ax)*(y-ay) - (by-ay)*(x-ax)
        area = edge(x0,y0,x1,y1,x2,y2)
        if not active or not area:
            continue
        left, right = max(0, min(x0,x1,x2)//16), min(319, max(x0,x1,x2)//16)
        top, bottom = max(0, min(y0,y1,y2)//16), min(239, max(y0,y1,y2)//16)
        for y in range(top, bottom+1):
            for x in range(left, right+1):
                tested += 1
                edges = (edge(x0,y0,x1,y1,16*x+8,16*y+8),
                         edge(x1,y1,x2,y2,16*x+8,16*y+8),
                         edge(x2,y2,x0,y0,16*x+8,16*y+8))
                if all(e >= 0 for e in edges) or all(e <= 0 for e in edges):
                    pixels[y*320+x] = color
                    covered += 1
    checksum = 0
    for p in pixels:
        checksum = (checksum*33+p) & 0xffffffff
    return pixels, checksum, sum(p != 0 for p in pixels), tested, covered


def checked_reference(records):
    if len(records) > 4096:
        raise ValueError("maximum 4096 triangle records per frame")
    for r in records:
        if len(r) != 8 or any(not isinstance(v, int) for v in r):
            raise ValueError("record must contain six integer raw coordinates, color, active")
        if any(not -8192 <= v <= 8191 for v in r[:6]) or not 0 <= r[6] <= 255 or r[7] not in (0, 1):
            raise ValueError("invalid coordinate, color or active flag")
    return records, reference(records)


def build(frames, out, frame_count=None, workers=1):
    frame_count = len(frames) if frame_count is None else frame_count
    if not 1 <= frame_count <= 65536:
        raise ValueError("frame count must be 1..65536")
    out.mkdir(parents=True, exist_ok=True)
    directory, payload, metrics = bytearray(), bytearray(), []
    start = 16 + frame_count*16
    pool = ProcessPoolExecutor(max_workers=workers) if workers > 1 else None
    results = pool.map(checked_reference, frames, chunksize=8) if pool else map(checked_reference, frames)
    for index, (records, result) in enumerate(results):
        pixels, checksum, nonzero, tested, covered = result
        directory += struct.pack('<4I', start+len(payload), len(records), checksum, nonzero)
        for r in records:
            payload += struct.pack('<6hBBH', *r, 0)
        # raw reference images are optional simulation artifacts, never board inputs.
        if frame_count <= 16:
            (out / f'frame_{index}.hex').write_text(''.join(f'{p:02x}\n' for p in pixels))
        metrics.append(dict(frame=index, triangles=len(records), checksum=checksum,
                            nonzero=nonzero, tested=tested, covered=covered))
        if (index+1) % 100 == 0:
            print(f'referenced {index+1}/{frame_count} frames', flush=True)
    if pool:
        pool.shutdown()
    size = start + len(payload)
    if size > 0x4000000:
        raise ValueError("asset exceeds reserved 64 mib ddr region")
    data = struct.pack('<4I', MAGIC, frame_count, size, 16) + directory + payload
    (out / 'scene_asset.bin').write_bytes(data)
    (out / 'scene_asset.hex').write_text(''.join(f'{v[0]:08x}\n' for v in struct.iter_unpack('<I', data)))
    (out / 'scene_metrics.json').write_text(json.dumps(metrics, indent=2)+'\n')
    (out / 'scene_metadata.h').write_text(
        f'#pragma once\n#define ASSET_FRAME_COUNT {frame_count}u\n#define ASSET_BYTES {size}u\n')
    (out / 'scene_metadata.svh').write_text(
        f"localparam logic [31:0] ASSET_MAGIC = 32'h{MAGIC:08x};\n"
        f'localparam integer ASSET_FRAME_COUNT = {frame_count};\n'
        f'localparam integer ASSET_BYTES = {size};\n'
        'localparam integer ASSET_RECORD_BYTES = 16;\n'
        'localparam integer ASSET_COLOR_LSB = 96;\n'
        'localparam integer ASSET_ACTIVE_BIT = 104;\n')
    print(f'frames={frame_count} bytes={size} output={out}')
    return data, metrics


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--frames', type=int, default=1800)
    parser.add_argument('--triangles', type=int, default=1000)
    parser.add_argument('--input', type=Path, help='json array of frames, each an array of triangle records')
    parser.add_argument('--output', type=Path, default=Path('build/scene'))
    parser.add_argument('--workers', type=int, default=1)
    args = parser.parse_args()
    if not 1 <= args.frames <= 65536 or not 0 <= args.triangles <= 4096:
        parser.error('frames must be 1..65536 and triangles 0..4096')
    if args.input:
        frames = json.loads(args.input.read_text())
        count = len(frames)
    else:
        frames = (stress_frame(f, args.triangles) for f in range(args.frames))
        count = args.frames
    build(frames, args.output, count, args.workers)


if __name__ == '__main__':
    main()
