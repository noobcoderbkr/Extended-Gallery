# Extended Gallery

<img src="flutter_app/assets/brand/logo.png" width="64" height="64" alt="Extended Gallery logo">

Version 2.1 introduces quiet, neutral controls and an original Offset Frame logo.
Fullscreen controls fade above the photo without moving or resizing it.
See the [design notes and original logo assets](docs/DESIGN.md).

[Korean](README.md) | **English**

A photo gallery and slideshow application with a Flutter main UI and a bundled Python/Pillow image engine. Select up to five folders and view their photos together. The original Tkinter version is also preserved.

Switch between Korean and English using the `Language` menu at the top of the window. Your choice is saved for the next launch.

## Flutter + Python Version (Windows)

The Flutter application owns the UI and slideshow while a bundled local Python
engine runs the existing Pillow image-processing code. Extract the full release
ZIP and run `ExtendedGallery.exe`; end users do not need Python installed.

Building requires Flutter 3.47.8, Python 3.13 x64 and Visual Studio's C++ tools.

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe scripts\build_flutter.py
```

Output: `dist_flutter/Extended-Gallery-Flutter-Windows-x64.zip`.
The original Tkinter version remains available using the instructions below.
See [architecture and development](docs/FLUTTER_PYTHON.md).

## Why the Original Python Version Exists

Extended Gallery was created to make it easier to enjoy photos stored in different locations without setting up a full photo management application. When photos are organized by date, event, or project, browsing one folder at a time means repeatedly stopping to open another folder. This application brings images from up to five folders into one viewing list so that you can browse them continuously.

It was designed for situations such as:

- Viewing travel, event, or photography collections spread across multiple folders.
- Reviewing a collection before organizing or selecting photos.
- Running an automatic slideshow for a presentation, exhibition, or personal viewing.
- Opening a single Windows executable when a more extensive photo management application is unnecessary.

The application focuses on reading and displaying images. It does not create a photo database or move or modify the original files. You can browse, advance through, and shuffle the selected photos while leaving your folder organization intact.

## Features

- Select up to five photo folders.
- View JPG, PNG, BMP, GIF, WEBP, and TIFF images.
- Move to the previous or next image.
- Start, pause, and stop a slideshow.
- Set the slideshow interval in seconds.
- Switch between sequential and random playback.
- Enter fullscreen automatically when a slideshow starts.
- Hide the toolbar and status bar automatically in fullscreen.
- Build a single-file Windows executable.
- Skip unreadable images and report folder access errors.
- Wrap toolbar controls to fit the window width.
- Switch between Korean and English without restarting, and remember the selected language.

## Project Structure

```text
.
|-- .github/
|   `-- workflows/
|       `-- ci.yml
|-- scripts/
|   |-- build_exe.bat
|   |-- build_exe.ps1
|   |-- build_exe.py
|   `-- run_app.bat
|-- tests/
|   |-- test_gallery.py
|   `-- test_language.py
|-- .gitattributes
|-- .gitignore
|-- flutter_app/
|-- python_worker/
|-- docs/FLUTTER_PYTHON.md
|-- gallery_app.py
|-- gallery_checks.py
|-- gallery_i18n.py
|-- gallery_runtime.py
|-- GITHUB_UPLOAD_COMMANDS.md
|-- LICENSE
|-- README.md
|-- README.en.md
|-- requirements-build.txt
`-- requirements.txt
```

## Run from Source (Original Python Version)

Python 3.10 or later with Tkinter is required. Windows is the primary target platform.

Run these commands from the project directory:

```powershell
python -m pip install -r requirements.txt
python gallery_app.py
```

On Windows, you can also use the batch launcher:

```bat
scripts\run_app.bat
```

To choose a specific Python executable, set `PYTHON_EXE` in Command Prompt:

```bat
set PYTHON_EXE=C:\Path\To\python.exe
scripts\run_app.bat
```

## Change Language

Open the `Language` menu at the top of the window and choose `한국어` (Korean) or `English`. Buttons, status text, empty-state messages, and application dialog titles and messages update immediately. Your current photo, playback order, interval, and playback state are preserved.

Korean is the default language. On Windows, your choice is stored in `%APPDATA%\ExtendedGallery\settings.json` and restored on the next launch. Operating-system controls, such as buttons in the folder picker, and system error details may follow your Windows display language.

## Usage

1. Press `O` to open the folder selection dialog.
2. Select the first photo folder.
3. Choose Yes when asked whether to add another folder, or No to finish selecting.
4. The application combines images from the selected folders. You can select up to five folders.

You can also pass folders on the command line. Duplicate folders are included only once, and the first five distinct folders are used.

```powershell
python gallery_app.py "C:\Photos\Travel" "D:\Photos\Family"
```

Images are grouped in folder selection order and sorted by filename within each folder. Subfolders are not scanned automatically. Only the first frame of a GIF or the first page of a multipage TIFF is displayed.

Folders that cannot be read are reported and skipped. If none of the selected folders can be read, the existing photo list is kept. Unreadable images are skipped for the current list, and playback stops if no readable images remain. Reopen the folders to retry files after repairing them.

## Keyboard Shortcuts

| Action | Key |
| --- | --- |
| Open folders | `O` |
| Start / pause | `Space` |
| Stop | `S` |
| Previous / next image | `Left`, `Right` |
| Toggle random playback | `R` |
| Toggle fullscreen / exit fullscreen | `F` / `Esc` |
| Adjust the slideshow interval | `+`, `-` |
| Close the application | `Q` |

When the interval input has focus, arrow and character keys edit the input instead of triggering application shortcuts. Press Enter to apply the value.

## Build the Windows Executable (Original Python Version)

PowerShell:

```powershell
.\scripts\build_exe.ps1
```

Command Prompt:

```bat
scripts\build_exe.bat
```

Both commands use the shared build script, `scripts/build_exe.py`. It installs the dependencies in `requirements-build.txt`, checks that the GUI can start, and builds the executable. It then runs the self-test and GUI smoke test against the built executable. A failure at any stage returns a nonzero exit code.

The output is `dist\GallerySlideshow.exe`. The executable keeps its original filename for compatibility, while the application title is Extended Gallery. Build outputs are excluded from Git by `.gitignore`. The copyright holder may distribute them through GitHub Releases or Actions artifacts; redistribution by others requires the copyright holder's prior written permission under the [LICENSE](LICENSE).

To specify Python and use build dependencies that are already installed:

```powershell
.\scripts\build_exe.ps1 -PythonExe "C:\Path\To\python.exe" -SkipInstall
```

## Tests

Run the regression tests for error handling, folder selection, keyboard input, toolbar layout, and build failures:

```powershell
python -m unittest discover -s tests -v
```

Run the self-test without opening a GUI:

```powershell
python gallery_app.py --self-test
```

Run the GUI smoke test:

```powershell
python gallery_app.py --smoke-test-gui
```

The diagnostics in `gallery_checks.py` use explicit condition checks so they remain active in optimized executables. Diagnostic results can also be written to a JSON file, including when using the windowed executable.

```powershell
python -OO gallery_app.py --self-test
python gallery_app.py --smoke-test-gui --test-report "$env:TEMP\gallery-gui-result.json"
```

GitHub Actions runs the regression tests, self-test, optimized diagnostics, and GUI smoke test on pushes and pull requests. Running the CI workflow manually also builds and verifies the Windows executable, then makes it available as an artifact.

## Upload to GitHub

Repository creation settings, upload commands, and troubleshooting are documented in the [GitHub upload guide (Korean)](GITHUB_UPLOAD_COMMANDS.md).

## License

Copyright © 2026 noobcoderbkr.

This project is licensed under the [Extended-Gallery Non-Commercial, No-Redistribution License](LICENSE).

- Only non-commercial use and private modification are permitted.
- Commercial use requires the copyright holder's prior written permission.
- Redistribution of the original or modified software, in whole or in part, in source code or executable form, requires the copyright holder's prior written permission.
- The original author's copyright notice and license must be retained.

Rights under GitHub's Terms of Service, including viewing and forking, and rights that cannot be restricted under applicable law remain unaffected. Third-party components remain subject to their respective licenses. See [LICENSE](LICENSE) for the full terms.
