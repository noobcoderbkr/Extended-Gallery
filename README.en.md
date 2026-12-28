# Extended Gallery

<img src="flutter_app/assets/brand/logo.png" width="64" height="64" alt="Extended Gallery logo">

[![Latest Release](https://img.shields.io/github/v/release/noobcoderbkr/Extended-Gallery?style=flat-square)](https://github.com/noobcoderbkr/Extended-Gallery/releases/latest)
[![CI](https://img.shields.io/github/actions/workflow/status/noobcoderbkr/Extended-Gallery/ci.yml?branch=main&label=CI&style=flat-square)](https://github.com/noobcoderbkr/Extended-Gallery/actions/workflows/ci.yml)
![Platform](https://img.shields.io/badge/platform-Windows%20x64-0078D4?style=flat-square)
![Stack](https://img.shields.io/badge/stack-Flutter%20%7C%20Python%2FPillow-02569B?style=flat-square)

[한국어](README.md) | **English**

A Windows desktop photo viewer that combines photos from multiple folders into a single slideshow.

**[Download Windows EXE](https://github.com/noobcoderbkr/Extended-Gallery/releases/latest/download/ExtendedGallery.exe)** · [Release notes](https://github.com/noobcoderbkr/Extended-Gallery/releases/latest)

## Architecture

```mermaid
flowchart LR
    UI["Flutter Desktop UI (Dart)"] <-->|"stdin/stdout JSON lines"| W["Local Python Worker"]
    W --> P["Pillow Decode & Downsample"]
    P -->|"Viewport-sized PNG (memory)"| UI
```

Flutter manages the window, controls, shortcuts, and playback state while `python_worker/gallery_worker.py` runs as a local child process for TIFF/EXIF normalization, decoding, and downsampling. No localhost port, external server, or API key is required.

## Engineering Highlights

- **~9.7× Faster Large-Folder Scanning**: Reusing directory entries for regular files while still resolving symlinks and Windows reparse points individually cut median scan time across **25 folders (10,000 photo entries + 2,000 other files)** on Windows from **1.1115 s to 0.1143 s**.
- **Automated Verification**: **59 Python tests**, **25 Flutter tests**, static analysis, Windows packaging, and standalone EXE smoke tests (including temp-file cleanup) passing. *(1 file-symlink test skipped on systems without symlink permission.)*
- **Zero-Install Distribution**: Ships as a standalone Windows x64 `ExtendedGallery.exe` with no Python installation required.

## Download and run

1. Download `ExtendedGallery.exe` from the link above.
2. Run the downloaded executable.

Built for Windows x64. No Python installation, ZIP extraction, or separate `backend`/`data` folders are required. Bundled runtime files unpack to a temporary directory and are cleaned up on exit. The executable is not digitally signed.

## Features

- Open photos from multiple folders with no folder count limit
- Supports JPG/JPEG, PNG, BMP, GIF, WEBP, and TIF/TIFF
- Previous/next navigation, automatic slideshow, pause, and random order
- Adjustable interval from 1 to 3,600 seconds with 1-second stepper arrows
- Fullscreen mode with auto-hiding controls
- Live Korean/English language switching with saved preference
- JPEG EXIF orientation fix, first-page TIFF rendering, and skipping unreadable images

Original photos are never moved or modified. Subfolders are not scanned recursively, and animated GIFs / multi-page TIFFs render the first frame/page.

## Source and build

The current app lives on `main` using the Flutter/Dart UI (`flutter_app/`) and bundled Python/Pillow worker (`python_worker/`). The original Tkinter app remains available as `gallery_app.py`.

Requirements: Windows x64, Flutter **3.47.8**, CPython **3.13 x64**, and Visual Studio **Desktop development with C++**.

```powershell
git clone https://github.com/noobcoderbkr/Extended-Gallery.git
cd Extended-Gallery
python -m venv .venv
.\.venv\Scripts\python.exe scripts\build_flutter.py
.\.venv\Scripts\python.exe scripts\build_single_exe.py
```

The standalone executable is written to `dist_single/ExtendedGallery.exe`.

- [Flutter/Python architecture and development](docs/FLUTTER_PYTHON.md)
- [Design notes and original logo assets](docs/DESIGN.md)

<details>
<summary>Run and build the original Python/Tkinter version</summary>

Python 3.10+ with Tkinter is required.

```powershell
python -m pip install -r requirements.txt
python gallery_app.py
python scripts/build_exe.py
```

</details>

## License

Copyright © 2026 noobcoderbkr.

This project uses the [Extended-Gallery Non-Commercial, No-Redistribution License](LICENSE). See [LICENSE](LICENSE) for full terms.
