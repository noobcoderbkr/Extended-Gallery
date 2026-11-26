"""Build and verify the Windows Flutter application and its local Python worker."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "flutter_app"
WORKER = ROOT / "python_worker"
FLUTTER_VERSION = "3.47.8"


def run(command: list[str], *, cwd: Path = ROOT, env: dict | None = None) -> None:
    subprocess.run(command, cwd=cwd, env=env, check=True)


def build(flutter: str, *, skip_install: bool = False, skip_tests: bool = False) -> Path:
    if sys.platform != "win32" or sys.version_info[:2] != (3, 13):
        raise RuntimeError("Use Windows x64 and CPython 3.13 to build this distribution")
    manifest = (APP / "pubspec.yaml").read_text(encoding="utf-8")
    app_version = re.search(r"^version:\s*(\d+\.\d+\.\d+)\+\d+\s*$", manifest, re.MULTILINE)
    if app_version is None:
        raise RuntimeError("Flutter version and build number are missing")
    app_version = app_version[1]
    dist = ROOT / "dist_flutter"
    dist.mkdir(exist_ok=True)
    env = dict(os.environ)
    env.update(FLUTTER_SUPPRESS_ANALYTICS="true", DART_SUPPRESS_ANALYTICS="true", PYTHONNOUSERSITE="1", PYTHONPATH="")
    # Exclude unrelated application DLL directories inherited from the shell.
    windows = Path(os.environ["SystemRoot"])
    git = shutil.which("git")
    cargo = shutil.which("cargo")
    env["PATH"] = os.pathsep.join(str(p) for p in [
        Path(flutter).parent, Path(sys.executable).parent, Path(sys.base_prefix),
        Path(sys.base_prefix) / "DLLs", Path(git).parent if git else windows / "System32",
        Path(cargo).parent if cargo else windows / "System32",
        windows / "System32", windows, windows / "System32/WindowsPowerShell/v1.0",
    ])
    version = json.loads(subprocess.check_output([flutter, "--version", "--machine"], env=env, text=True))
    if version.get("frameworkVersion") != FLUTTER_VERSION:
        raise RuntimeError(f"Use Flutter {FLUTTER_VERSION} for the pinned build")
    if not skip_install:
        run([sys.executable, "-m", "pip", "install", "--require-hashes", "--only-binary=:all:",
             "-r", str(WORKER / "requirements-build.lock")], env=env)
    import importlib.metadata
    for name, expected in (("Pillow", "13.0.0"), ("PyInstaller", "6.22.3")):
        if importlib.metadata.version(name) != expected:
            raise RuntimeError(f"Expected {name} {expected}")
    run([sys.executable, "-m", "PyInstaller", "--noconfirm", "--clean", "--onedir", "--console",
         "--optimize", "2", "--name", "gallery_worker", "--paths", str(ROOT),
         "--distpath", str(WORKER / "dist"), "--workpath", str(WORKER / "build"),
         "--specpath", str(WORKER), "--exclude-module", "tkinter", "--exclude-module", "numpy",
         "--exclude-module", "pandas", "--exclude-module", "matplotlib",
         "--add-data", "../LICENSE:.", "--add-data", "../third_party_licenses:third_party_licenses",
         str(WORKER / "gallery_worker.py")], env=env)
    worker_exe = WORKER / "dist/gallery_worker/gallery_worker.exe"
    env["GALLERY_TEST_WORKER"] = str(worker_exe)
    run([flutter, "pub", "get", "--enforce-lockfile"], cwd=APP, env=env)
    if not skip_tests:
        run([sys.executable, "-m", "unittest", "discover", "-s", "tests", "-v"], env=env)
        run([flutter, "analyze", "--no-pub"], cwd=APP, env=env)
        run([flutter, "test", "--no-pub"], cwd=APP, env=env)
    run([flutter, "build", "windows", "--release", "--no-pub",
         "--split-debug-info=" + str(APP / "build/symbols")], cwd=APP, env=env)
    release = APP / "build/windows/x64/runner/Release"
    if not (release / "ExtendedGallery.exe").is_file() or not (release / "backend/gallery_worker.exe").is_file():
        raise RuntimeError("Flutter executable or bundled Python worker is missing")
    with tempfile.TemporaryDirectory(prefix="flutter-gallery-package-", dir=dist) as temporary:
        stage = Path(temporary) / "Extended-Gallery-Flutter-Windows-x64"
        stage.mkdir()
        for item in release.iterdir():
            if item.is_dir() and item.name in ("data", "backend"):
                shutil.copytree(item, stage / item.name)
            elif item.is_file() and (item.name == "ExtendedGallery.exe" or item.suffix.lower() == ".dll"):
                shutil.copyfile(item, stage / item.name)
        shutil.copyfile(ROOT / "LICENSE", stage / "LICENSE")
        shutil.copytree(ROOT / "third_party_licenses", stage / "third_party_licenses")
        shutil.copyfile(ROOT / "THIRD_PARTY_NOTICES.md", stage / "THIRD_PARTY_NOTICES.md")
        (stage / "README.txt").write_text(
            f"Extended Gallery {app_version} - Flutter + local Python\n\n"
            "ZIP을 모두 압축 해제한 뒤 ExtendedGallery.exe를 실행하세요.\n"
            "Python 별도 설치는 필요 없습니다. backend와 data 폴더를 함께 유지하세요.\n"
            "O: 폴더 열기 / Space: 재생·일시정지 / 방향키: 사진 이동 / F, Esc: 전체화면\n\n"
            "Extract the entire ZIP and run ExtendedGallery.exe. No Python installation is required.\n"
            "Keep the backend, data and DLL files together.\n"
            "O: open folders; Space: play/pause; arrow keys: navigation; F/Esc: fullscreen.\n\n"
            "Non-commercial use and private modification only. Commercial use and redistribution\n"
            "of original or modified copies require prior written permission. Retain copyright\n"
            "and license notices. GitHub, applicable-law and third-party exceptions apply.\n"
            "See LICENSE and THIRD_PARTY_NOTICES.md. This build is not digitally signed.\n",
            encoding="utf-8")
        # Exercise the distribution from a separate working directory, without Python on PATH.
        checks = Path(temporary) / "checks"
        checks.mkdir()
        from PIL import Image
        photo_dir = checks / "사진 폴더"
        photo_dir.mkdir()
        Image.new("RGB", (400, 200), "#4488bb").save(photo_dir / "a_사진.tiff")
        Image.new("RGB", (300, 200), "#bb8844").save(photo_dir / "z_photo.jpg")
        test_env = dict(env)
        test_env["PATH"] = str(windows / "System32") + os.pathsep + str(windows)
        test_env["APPDATA"] = str(checks / "appdata")
        for key in ("PYTHONHOME", "PYTHONPATH", "TCL_LIBRARY", "TK_LIBRARY", "GALLERY_TEST_WORKER"):
            test_env.pop(key, None)
        report = checks / "gui.json"
        subprocess.run([str(stage / "ExtendedGallery.exe"), "--smoke-test-gui", "--test-report", str(report), str(photo_dir)],
                       cwd=checks, env=test_env, check=True, timeout=90)
        results = json.loads(report.read_text(encoding="utf-8"))
        if results.get("status") != "ok" or results.get("backend") != "bundled-python":
            raise RuntimeError(f"Bundled application diagnostic failed: {results}")
        info = {"application": "Extended Gallery", "version": app_version, "platform": "Windows x64",
                "architecture": "Flutter UI + bundled local Python worker over stdio JSON",
                "flutter": version["frameworkVersion"], "flutter_revision": version["frameworkRevision"],
                "python": sys.version.split()[0], "pillow": "13.0.0", "pyinstaller": "6.22.3",
                "code_signing": "Not signed", "bundled_gui_check": results}
        (stage / "BUILD-INFO.json").write_text(json.dumps(info, ensure_ascii=False, indent=2), encoding="utf-8")
        hashes = [(hashlib.sha256(p.read_bytes()).hexdigest(), p.relative_to(stage).as_posix())
                  for p in sorted(stage.rglob("*")) if p.is_file()]
        (stage / "SHA256SUMS.txt").write_text("".join(f"{value}  {name}\n" for value, name in hashes), encoding="utf-8")
        output = dist / "Extended-Gallery-Flutter-Windows-x64.zip"
        with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
            for path in sorted(stage.rglob("*")):
                if path.is_file():
                    archive.write(path, path.relative_to(stage.parent))
        with zipfile.ZipFile(output) as archive:
            if archive.testzip() is not None:
                raise RuntimeError("Distribution ZIP integrity check failed")
        (dist / "SHA256SUMS.txt").write_text(hashlib.sha256(output.read_bytes()).hexdigest() + "  " + output.name + "\n", encoding="utf-8")
        (dist / "validation.json").write_text(json.dumps(info, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Built and verified: {output}", flush=True)
    return output


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--flutter", default=shutil.which("flutter"))
    parser.add_argument("--skip-install", action="store_true")
    parser.add_argument("--skip-tests", action="store_true")
    args = parser.parse_args()
    if not args.flutter:
        parser.error("Flutter SDK was not found; add it to PATH or pass --flutter")
    try:
        build(str(Path(args.flutter).resolve()), skip_install=args.skip_install, skip_tests=args.skip_tests)
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
        print(f"Build failed: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
