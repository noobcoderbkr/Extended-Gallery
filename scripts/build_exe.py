from __future__ import annotations

import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path


PROJECT_ROOT = Path(__file__).resolve().parent.parent
EXECUTABLE_NAME = "GallerySlideshow"

sys.path.insert(0, str(PROJECT_ROOT))
from gallery_runtime import configure_tk_library_paths


def build(skip_install: bool = False) -> Path:
    if not skip_install:
        subprocess.run(
            [sys.executable, "-m", "pip", "install", "-r", "requirements-build.txt"],
            cwd=PROJECT_ROOT, check=True,
        )
    configure_tk_library_paths()
    subprocess.run(
        [sys.executable, "gallery_app.py", "--smoke-test-gui"],
        cwd=PROJECT_ROOT, check=True, timeout=120,
    )
    subprocess.run(
        [sys.executable, "-m", "PyInstaller", "--noconfirm", "--clean", "--onefile",
         "--windowed", "--optimize", "2", "--name", EXECUTABLE_NAME,
         "--exclude-module", "numpy", "--exclude-module", "pandas",
         "--exclude-module", "matplotlib", "gallery_app.py"],
        cwd=PROJECT_ROOT, check=True,
    )
    executable = PROJECT_ROOT / "dist" / f"{EXECUTABLE_NAME}.exe"
    if not executable.is_file():
        raise RuntimeError(f"Build output is missing: {executable}")

    with tempfile.TemporaryDirectory(prefix="gallery-build-check-") as tmp:
        for check in ("self-test", "smoke-test-gui"):
            report = Path(tmp) / f"{check}.json"
            subprocess.run(
                [str(executable), f"--{check}", "--test-report", str(report)],
                cwd=PROJECT_ROOT, check=True, timeout=120,
            )
            result = json.loads(report.read_text(encoding="utf-8"))
            if result.get("status") != "ok" or result.get("check") != check:
                raise RuntimeError(f"Executable diagnostic failed: {result}")
            print(f"EXE {check}: OK", flush=True)
    return executable


def main() -> int:
    parser = argparse.ArgumentParser(description="Build and verify the Windows executable.")
    parser.add_argument("--skip-install", action="store_true", help="Use already installed build dependencies.")
    args = parser.parse_args()
    try:
        executable = build(skip_install=args.skip_install)
    except subprocess.CalledProcessError as exc:
        print(f"Build failed: command exited with code {exc.returncode}", file=sys.stderr)
        return exc.returncode or 1
    except (ImportError, OSError, RuntimeError, ValueError, subprocess.TimeoutExpired) as exc:
        print(f"Build failed: {exc}", file=sys.stderr)
        return 1
    print(f"EXE created and verified: {executable}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
