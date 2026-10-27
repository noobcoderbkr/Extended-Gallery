# Extended Gallery

<img src="https://raw.githubusercontent.com/noobcoderbkr/Extended-Gallery/30a48911b178099e452bf700dd00bad610607cd6/flutter_app/assets/brand/logo.png" width="64" height="64" alt="Extended Gallery logo">

[한국어](README.md) | **English**

A Windows photo viewer that brings photos from multiple folders into one slideshow.

**[Download the Windows EXE](https://github.com/noobcoderbkr/Extended-Gallery/releases/latest/download/ExtendedGallery.exe)** · [Release notes](https://github.com/noobcoderbkr/Extended-Gallery/releases/latest)

## Download and Run

1. Download `ExtendedGallery.exe` using the link above.
2. Run the downloaded EXE.

Windows x64 is required. No Python installation, ZIP extraction, or separate `backend`/`data` folders are needed. Bundled components are extracted to a temporary directory at launch and removed after the app exits. The executable is not digitally signed.

## Features

- Open photo folders from different locations without a folder-count limit
- JPG/JPEG, PNG, BMP, GIF, WEBP, and TIF/TIFF support
- Previous/next navigation, automatic slideshows, pause, and shuffle
- Adjustable display intervals from 1 to 3,600 seconds, with arrows for one-second steps
- Fullscreen viewing with automatically hidden controls
- Korean/English language selection, remembered between launches
- JPEG EXIF orientation correction, TIFF first-page display, and skipping unreadable images

Original photos are not moved or modified. Subfolders are not scanned automatically. Only the first frame of a GIF or the first page of a multipage TIFF is shown.

## Usage

1. Click **Open folders** or press `O`.
2. Select a photo folder. Choose **Add folder** to add another location.
3. Choose **Open n folders** to combine existing folders with the new selection.
   Use the **red ×** beside a folder to remove it from the list without deleting it.
   **Cancel** keeps the previous folders and playback state.
4. Use the play button or `Space` to start the slideshow. Playback starts in fullscreen.

Photos are combined in folder-selection order and sorted by filename within each folder. Move the mouse or press `Tab` to reveal hidden fullscreen controls.

The review dialog shows recently selected folders first. There is no folder-count limit. Use the red × buttons to remove folders from the selection.

### Language and License Menu

Open **More (⋯)** in the upper-right corner and choose `한국어` or `English`. The current photo and playback state are preserved. Your choice is saved to `%APPDATA%\ExtendedGallery\settings.json`.

Choose **About & licenses** in the same menu for the project license and third-party notices. Some text in the Windows folder picker follows your operating system's display language.

### Keyboard Shortcuts

| Action | Key |
| --- | --- |
| Open folders | `O` |
| Play / pause | `Space` |
| Stop playback | `S` |
| Previous / next photo | `←` / `→` |
| Toggle shuffle | `R` |
| Toggle fullscreen | `F` |
| Exit fullscreen | `Esc` |
| Increase / decrease interval | `+` / `-` |
| Reveal hidden fullscreen controls | `Tab` |
| Quit | `Q` |

When the interval field has focus, arrow and character keys edit the input. Press `Enter` to apply the value.

## Source and Developer Builds

The release app uses a Flutter/Dart UI with a local Python/Pillow image engine. Its source is currently on the **[feature/flutter-python-desktop branch](https://github.com/noobcoderbkr/Extended-Gallery/tree/feature/flutter-python-desktop)**. The `gallery_app.py` on `main` is the original Tkinter version.

Building requires Windows x64, Flutter **3.47.8**, CPython **3.13 x64**, and Visual Studio's **Desktop development with C++** tools. Run these commands in a development environment where Flutter is available:

```powershell
git clone --branch feature/flutter-python-desktop --single-branch https://github.com/noobcoderbkr/Extended-Gallery.git
cd Extended-Gallery
python -m venv .venv
.\.venv\Scripts\python.exe scripts\build_flutter.py
.\.venv\Scripts\python.exe scripts\build_single_exe.py
```

The final standalone file is `dist_single/ExtendedGallery.exe`. The ZIP in `dist_flutter/` is an intermediate bundle used to create it. The first build script runs Python regression tests, Flutter analysis/tests, and real application diagnostics. The second verifies standalone execution and temporary-file cleanup.

- [Flutter/Python architecture and development](https://github.com/noobcoderbkr/Extended-Gallery/blob/feature/flutter-python-desktop/docs/FLUTTER_PYTHON.md)
- [Design notes and original logo assets](https://github.com/noobcoderbkr/Extended-Gallery/blob/feature/flutter-python-desktop/docs/DESIGN.md)

<details>
<summary>Run and build the original Python/Tkinter version</summary>

Python 3.10 or later with Tkinter is required. Run from its source directory:

```powershell
python -m pip install -r requirements.txt
python gallery_app.py
```

Build the original Windows executable:

```powershell
python scripts/build_exe.py
```

The original version produces `dist/GallerySlideshow.exe`, distinct from the Flutter standalone `ExtendedGallery.exe`. Its language selection is in the top-level `Language` menu.

</details>

## License

Copyright © 2026 noobcoderbkr.

This project uses the [Extended-Gallery Non-Commercial, No-Redistribution License](LICENSE).

- Non-commercial use and private modification are permitted.
- Commercial use requires the copyright holder's prior written permission.
- Redistribution of original or modified copies, in whole or in part, in source or executable form, requires prior written permission.
- The original author's copyright notice and license must be retained.

Rights under GitHub's Terms of Service, including viewing and forking, and rights that cannot be restricted under applicable law remain unaffected. Third-party components retain their own licenses. See [LICENSE](LICENSE) for the full terms.
