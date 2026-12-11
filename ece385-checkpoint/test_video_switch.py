"""test dual-video loading, cpu selection, and the actual rtl display path."""
import argparse
import ctypes as ct
import json
from pathlib import Path
import struct
import subprocess
import tempfile

from build_scene_asset import build, stress_frame
from test_scene_asset import RTL

ROOT = Path(__file__).resolve().parent
EXPECTED = [(0, 0), (0, 1), (0, 2), (0, 0), (1, 0), (1, 1),
            (1, 0), (0, 0), (1, 0), (0, 0), (0, 1)]
REQUESTS = [0, 0, 0, 1, 1, 1, 0, 1, 0, 0, 0]


def fixture(out):
    scenes = [[stress_frame(0, 12), [], stress_frame(2, 17)],
              [stress_frame(19, 17), stress_frame(20, 12)]]
    assets, all_metrics, pixels = [], [], []
    for video, frames in enumerate(scenes):
        directory = out / f'video{video+1}'
        data, metrics = build(frames, directory)
        assets.append(data)
        all_metrics.extend(metrics)
        for frame in range(len(frames)):
            pixels.append((directory / f'frame_{frame}.hex').read_text())
        words = (directory / 'scene_asset.hex').read_text()
        (out / f'video{video+1}.hex').write_text(words + '00000000\n' * (20000-len(data)//4))
    (out / 'pixels.hex').write_text(''.join(pixels))
    (out / 'stats.hex').write_text(''.join(f'{m[k]:08x}\n' for m in all_metrics for k in ('tested', 'covered')))
    return assets


def cpu_checks(out, assets):
    subprocess.run(['cc', '-std=c11', '-O2', '-shared', '-fPIC', 'scene_asset.c',
                    'raster.c', '-o', str(out/'scene.so')], cwd=ROOT, check=True)
    lib = ct.CDLL(str(out/'scene.so'))
    class Asset(ct.Structure):
        _fields_ = [('data', ct.c_void_p), ('frames', ct.c_uint32), ('bytes', ct.c_uint32)]
    class Playback(ct.Structure):
        _fields_ = [('video', ct.c_uint32), ('frame', ct.c_uint32)]
    class Stats(ct.Structure):
        _fields_ = [('tested', ct.c_uint32), ('covered', ct.c_uint32)]
    class Frame(ct.Structure):
        _fields_ = [(name, ct.c_uint32) for name in ('offset', 'count', 'checksum', 'nonzero')]
    lib.video_open.argtypes = [ct.POINTER(Asset), ct.c_void_p, ct.c_size_t]
    lib.video_next.argtypes = [ct.POINTER(Playback), ct.c_uint32, ct.c_uint32]
    lib.scene_render.argtypes = [ct.POINTER(Asset), ct.c_uint32, ct.c_void_p, ct.POINTER(Stats), ct.POINTER(Frame)]
    raw = [ct.create_string_buffer(data) for data in assets]
    metrics = [json.loads((out/f'video{i+1}'/'scene_metrics.json').read_text()) for i in range(2)]
    scenes = [Asset(), Asset()]
    for i in range(2):
        assert lib.video_open(ct.byref(scenes[i]), raw[i], len(assets[i])) == 1
    playback = Playback(0, 0)
    buffers = [(ct.c_uint8*76800)(), (ct.c_uint8*76800)()]
    for number, ((video, frame), requested) in enumerate(zip(EXPECTED, REQUESTS)):
        assert (playback.video, playback.frame) == (video, frame)
        pixels = buffers[(number+1) % 2]
        stats, info = Stats(), Frame()
        assert lib.scene_render(ct.byref(scenes[video]), frame, pixels, ct.byref(stats), ct.byref(info))
        expected = metrics[video][frame]
        assert (stats.tested, stats.covered) == (expected['tested'], expected['covered'])
        reference = bytes(int(v, 16) for v in (out/f'video{video+1}'/f'frame_{frame}.hex').read_text().split())
        assert bytes(pixels) == reference
        lib.video_next(ct.byref(playback), requested, scenes[video].frames)
    for offset, value in [(0, 0), (4, 0), (8, 0xffffffff), (12, 0), (16, 0xfffffff0), (20, 1001)]:
        bad = bytearray(assets[0])
        struct.pack_into('<I', bad, offset, value)
        assert not lib.video_open(ct.byref(Asset()), ct.create_string_buffer(bytes(bad)), len(bad))
    assert not lib.video_open(ct.byref(Asset()), raw[0], len(assets[0])-1)
    print('cpu dual-video pixels, restart/reselect/loop policy and invalid assets PASS')


def loader_checks(out, assets):
    # execute the real loader with xsct commands replaced by an in-memory board.
    setup = r'''
set video1_file [file join [pwd] video1 scene_asset.bin]
set video2_file [file join [pwd] video2 scene_asset.bin]
set application_elf $video1_file
proc mwr {address value} {set ::board($address) $value}
proc mrd {flag address} {
    set key [format 0x%08x $address]
    if {$::corrupt_readback && $key eq "0x84000000"} {return 0}
    if {$::hex_output} {return [format 0x%08x $::board($key)]}
    return [expr {$::board($key)+0}]
}
proc stop {} {}
proc dow {args} {
    puts DOWNLOAD
    if {[lindex $args 0] eq "-data"} {
        set f [open [lindex $args 1] rb]
        set header [read $f 16]
        close $f
        for {set offset 0} {$offset < 16} {incr offset 4} {
            set key [format 0x%08x [expr {[lindex $args 2]+$offset}]]
            set ::board($key) [video_u32 $header $offset]
        }
    }
}
proc con {} {puts STARTED}
if {[catch {source [lindex $argv 0]} message]} {puts stderr $message; exit 1}
'''
    def run(hex_output=False, corrupt_readback=False):
        # tclsh reads its script from stdin; pass the source filename as a tcl list.
        script = (f'set argv [list {{{ROOT / "load_videos.tcl"}}}]\n'
                  f'set hex_output {int(hex_output)}\nset corrupt_readback {int(corrupt_readback)}\n' + setup)
        return subprocess.run(['tclsh'], input=script, text=True, cwd=out, capture_output=True)
    for hexadecimal in (False, True):
        result = run(hexadecimal)
        assert result.returncode == 0 and 'STARTED' in result.stdout, result.stderr
        assert result.stdout.count('DOWNLOAD') == 3
    result = run(corrupt_readback=True)
    assert result.returncode != 0 and 'STARTED' not in result.stdout
    path = out/'video2'/'scene_asset.bin'
    for offset, value in [(0, 0), (4, 65537), (8, 0xffffffff), (12, 0), (16, 0xfffffff0), (20, 1001), (28, 76801)]:
        bad = bytearray(assets[1])
        struct.pack_into('<I', bad, offset, value)
        path.write_bytes(bad)
        result = run()
        assert result.returncode != 0 and 'DOWNLOAD' not in result.stdout, result.stdout
    path.unlink()
    assert run().returncode != 0
    with path.open('wb') as f:
        f.truncate(0x04000000)
    result = run()
    assert result.returncode != 0 and 'DOWNLOAD' not in result.stdout
    path.write_bytes(assets[1])
    print('dual loader decimal/hex readbacks and pre-download input rejection PASS')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--fixture-only', type=Path)
    parser.add_argument('--cpu-only', action='store_true')
    args = parser.parse_args()
    if args.fixture_only:
        fixture(args.fixture_only.resolve())
        return
    with tempfile.TemporaryDirectory(prefix='video switching ') as work:
        out = Path(work)
        assets = fixture(out)
        cpu_checks(out, assets)
        loader_checks(out, assets)
        if args.cpu_only:
            return
        subprocess.run(['iverilog', '-g2012', '-s', 'video_switch_tb', '-I.', '-o', str(out/'tb'),
                        *[name for name in RTL if name != 'ddr_scene_tb.sv'],
                        'video_selector.sv', 'video_switch_tb.sv'], cwd=ROOT, check=True)
        subprocess.run(['vvp', str(out/'tb'), f'+ASSET={out}/video1.hex', f'+ASSET2={out}/video2.hex',
                        f'+PIXELS={out}/pixels.hex', f'+STATS={out}/stats.hex'], check=True, timeout=240)


if __name__ == '__main__':
    main()
