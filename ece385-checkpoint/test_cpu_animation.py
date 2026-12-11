from pathlib import Path
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parent


def main():
    with tempfile.TemporaryDirectory() as work:
        executable = Path(work) / "cpu_animation_benchmark"
        subprocess.run(
            [
                "cc",
                "-std=c11",
                "-Wall",
                "-Wextra",
                "-Werror",
                "-O2",
                "cpu_animation_benchmark.c",
                "raster.c",
                "-o",
                str(executable),
            ],
            cwd=ROOT,
            check=True,
        )
        subprocess.run([str(executable)], cwd=ROOT, check=True)


if __name__ == "__main__":
    main()
