"""validate the common asset, real cpu rasterizer and ddr hardware path."""
import argparse
import ctypes as ct
import json
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile
from build_scene_asset import build, stress_frame

ROOT = Path(__file__).resolve().parent
RTL = ['rasterizer.sv', 'framebuffer.sv', 'axi_scene_reader.sv',
       'scene_stream_renderer.sv', 'ddr_gpu_framebuffer.sv', 'scanout.sv', 'ddr_scene_tb.sv']


def fixture(out, stress=False):
    edge_cases = [[-16,-16,64,0,0,64,255,1], [0,0,0,0,0,0,12,1],
                  [6000,6000,6100,6000,6000,6100,33,1],
                  [5000,3700,5200,3700,5000,3900,51,1],
                  [0,0,100,0,0,100,45,0]]
    frames = [stress_frame(0, 1000 if stress else 12), [], edge_cases,
              stress_frame(19, 1000 if stress else 17)]
    data, metrics = build(frames, out)
    (out/'pixels.hex').write_text(''.join((out/f'frame_{i}.hex').read_text() for i in range(4)))
    (out/'stats.hex').write_text(''.join(f'{m[k]:08x}\n' for m in metrics for k in ('tested','covered')))
    # pad the simulation memory image to its declared depth to avoid readmemh warnings.
    with (out/'scene_asset.hex').open('a') as f:
        f.write('00000000\n' * (20000-len(data)//4))
    return data, metrics


def cpu_checks(out, data, metrics):
    libpath = out/'scene.so'
    subprocess.run(['cc','-std=c11','-Wall','-Wextra','-Werror','-O2','-shared','-fPIC',
                    'scene_asset.c','raster.c','-o',str(libpath)], cwd=ROOT, check=True)
    lib = ct.CDLL(str(libpath))
    class Asset(ct.Structure):
        _fields_ = [('data',ct.POINTER(ct.c_uint8)),('frames',ct.c_uint32),('bytes',ct.c_uint32)]
    class Frame(ct.Structure):
        _fields_ = [(n,ct.c_uint32) for n in ('offset','count','checksum','nonzero')]
    class Stats(ct.Structure):
        _fields_ = [('tested',ct.c_uint32),('covered',ct.c_uint32)]
    lib.scene_open.argtypes = [ct.POINTER(Asset),ct.c_void_p,ct.c_size_t]
    lib.scene_render.argtypes = [ct.POINTER(Asset),ct.c_uint32,ct.POINTER(ct.c_uint8),ct.POINTER(Stats),ct.POINTER(Frame)]
    raw = (ct.c_uint8*len(data)).from_buffer_copy(data)
    asset = Asset()
    assert lib.scene_open(ct.byref(asset),raw,len(data)) == 1
    buffers = [(ct.c_uint8*76800)(), (ct.c_uint8*76800)()]
    for n in range(9):
        index = n % 4
        stats, frame = Stats(), Frame()
        pixels = buffers[(n+1)%2]
        assert lib.scene_render(ct.byref(asset),index,pixels,ct.byref(stats),ct.byref(frame)) == 1
        expected = bytes(int(v,16) for v in (out/f'frame_{index}.hex').read_text().split())
        assert bytes(pixels) == expected
        assert (stats.tested,stats.covered) == (metrics[index]['tested'],metrics[index]['covered'])
    for offset, value in [(0,0), (4,0), (8,0xffffffff), (12,0), (4,65537)]:
        bad = bytearray(data)
        struct.pack_into('<I',bad,offset,value)
        raw_bad = (ct.c_uint8*len(bad)).from_buffer_copy(bad)
        assert lib.scene_open(ct.byref(Asset()),raw_bad,len(bad)) == 0
    for offset, value in [(16,0xfffffff0), (20,4097), (28,76801),
                          (struct.unpack_from('<I',data,16)[0],0x7fff),
                          (struct.unpack_from('<I',data,16)[0]+12,0x201)]:
        bad = bytearray(data)
        struct.pack_into('<I',bad,offset,value)
        raw_bad = (ct.c_uint8*len(bad)).from_buffer_copy(bad)
        bad_asset = Asset()
        assert lib.scene_open(ct.byref(bad_asset),raw_bad,len(bad)) == 1
        assert lib.scene_render(ct.byref(bad_asset),0,buffers[0],ct.byref(Stats()),ct.byref(Frame())) == 0
    subprocess.run(['cc','-std=c11','-Wall','-Wextra','-Werror','-O2',
                    'scene_asset_benchmark.c','scene_asset.c','raster.c','-o',str(out/'benchmark')],cwd=ROOT,check=True)
    subprocess.run([str(out/'benchmark'),str(out/'scene_asset.bin')],check=True)
    print('cpu full pixel comparisons, statistics, loop reuse and malformed assets PASS')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--fixture-only',type=Path)
    parser.add_argument('--cpu-only',action='store_true')
    parser.add_argument('--stress',action='store_true', help='1000-record frames crossing 4 kib boundaries')
    parser.add_argument('--asset-dir',type=Path, help='validate every frame of an already generated full asset on the host')
    args = parser.parse_args()
    if args.asset_dir:
        directory = args.asset_dir.resolve()
        metrics = json.loads((directory/'scene_metrics.json').read_text())
        with tempfile.TemporaryDirectory() as work:
            executable = str(Path(work)/'benchmark')
            subprocess.run(['cc','-std=c11','-Wall','-Wextra','-Werror','-O2',
                            'scene_asset_benchmark.c','scene_asset.c','raster.c','-o',executable],cwd=ROOT,check=True)
            result = subprocess.run([executable,str(directory/'scene_asset.bin')],
                                    text=True,capture_output=True,check=True)
        lines = result.stdout.splitlines()
        assert len(lines) == len(metrics)+1
        for n, line in enumerate(lines):
            fields = dict(word.split('=') for word in line.split() if '=' in word)
            index = n % len(metrics)
            assert int(fields['frame']) == index
            for key in ('tested','covered','nonzero'):
                assert int(fields[key]) == metrics[index][key]
            assert int(fields['writes']) == metrics[index]['covered']
            assert int(fields['checksum'],16) == metrics[index]['checksum']
        print(f'all {len(metrics)} frames plus looped frame zero: checksums and statistics PASS')
        return
    if args.fixture_only:
        fixture(args.fixture_only, args.stress)
        return
    with tempfile.TemporaryDirectory() as work:
        out = Path(work)
        data, metrics = fixture(out, args.stress)
        cpu_checks(out,data,metrics)
        if args.cpu_only:
            return
        if not shutil.which('iverilog'):
            raise SystemExit('iverilog unavailable; use --cpu-only and run sim_ddr.tcl in Vivado for RTL')
        subprocess.run(['iverilog','-g2012','-s','packed_framebuffer_tb','-I.',
                        '-o',str(out/'framebuffer_tb'),'framebuffer.sv',
                        'packed_framebuffer_tb.sv'],cwd=ROOT,check=True)
        subprocess.run(['vvp',str(out/'framebuffer_tb')],check=True,timeout=120)
        subprocess.run(['iverilog','-g2012','-s','ddr_scene_tb','-I.', '-o',str(out/'tb'),*RTL],cwd=ROOT,check=True)
        base = ['vvp',str(out/'tb'),f'+ASSET={out}/scene_asset.hex',
                f'+PIXELS={out}/pixels.hex',f'+STATS={out}/stats.hex']
        runs = [[]] if args.stress else [[],['+RESET_MID']] + [[f'+FAULT={i}'] for i in range(1,8)]
        for extra in runs:
            subprocess.run(base+extra,check=True,timeout=120)


if __name__ == '__main__':
    main()
