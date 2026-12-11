from pathlib import Path
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parent


def run(*args):
    # run each simulator command from the directory containing the rtl files.
    subprocess.run(args, cwd=ROOT, check=True)


def main():
    with tempfile.TemporaryDirectory() as work:
        # keep the generated simulator executable outside the repository.
        executable = Path(work) / "seven_triangle_tb"
        # compile the rasterizer, framebuffer controller, scanout, and
        # testbench. the include path lets framebuffer.sv find scene.svh.
        run(
            "iverilog", "-Wall", "-g2012", "-I", str(ROOT),
            "-s", "tb", "-o", str(executable),
            "rasterizer.sv", "framebuffer.sv", "scanout.sv",
            "seven_triangle_tb.sv", "sim/xpm_memory_sdpram_model.sv",
        )
        # execute the compiled simulation and show its display output.
        run("vvp", str(executable))


if __name__ == "__main__":
    main()
