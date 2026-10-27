# Flutter + Python desktop application

The Flutter app lives in `flutter_app/`. The original Tkinter app remains available
as `gallery_app.py`. The Windows Flutter distribution includes its own Python image
engine, so end users do not need Python installed.

## Responsibilities

- Flutter/Dart owns the window, controls, keyboard shortcuts, playback state,
  language selection and presentation of the decoded image.
- `python_worker/gallery_worker.py` runs as a bundled child process and imports
  the existing `gallery_core.py`, `gallery_images.py` and `gallery_i18n.py`.
- Pillow handles TIFF, JPEG EXIF orientation, decoding and downsampling. The
  worker returns a viewport-sized PNG in memory; it does not save converted photos.
- A small Windows host channel provides the native folder picker, fullscreen and
  orderly window close without third-party desktop plugins.

This is a **local process bridge**, not a network server and not an interpreter
embedded into Flutter's own process. No localhost port, HTTP API, API key or remote
service is needed. CPU-heavy Python work does not run on Flutter's UI thread.
This initial integration targets Windows x64. Android/iOS need a different
embedding/distribution design and are not implemented by this desktop worker.

## Local protocol

Folder selection supports up to 20 unique folders. The review dialog can combine
the current list with additional selections or replace it with only the latest
native picker batch. Cancelling restores the previous list and playback state;
cancelling an additional native picker returns to review without applying it.
The worker independently rejects requests for more than 20 folders.

The transport is UTF-8 JSON lines over redirected stdin/stdout. Each request has
an integer `id`, a named `method` and an object `params`. Responses repeat `id`
and contain either `ok: true, result` or `ok: false, error`.

Allowed operations are `ping`, `scan`, `render`, `load_settings`, `save_settings`
and `shutdown`. There is deliberately no arbitrary `eval`, shell or code-execution
operation. Rendering only accepts image paths returned by the current folder scan.
Requests are bounded; source images retain the existing pixel limit and rendered
output is limited to 4096 pixels per side / roughly 4K output pixels.

The controller coalesces navigation requests, discards stale results, bounds its
image cache, skips corrupt files and counts the slideshow interval from when a
photo is ready. A stopped or timed-out worker can be reconnected. Closing the app
closes the pipe and waits briefly before terminating its own worker if necessary.

## Build

Install Flutter **3.47.8**, Python **3.13 x64**, and Visual Studio's Desktop
development with C++ workload. The reproducible build dependencies are pinned in
`python_worker/requirements-build.lock` (Windows CPython 3.13 wheels).

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe scripts\build_flutter.py
```

The script builds the Python worker first, then Flutter, runs the test suites,
checks the final bundled app using its real Python engine, and writes a ZIP to
`dist_flutter/`. Keep the entire ZIP contents together; the Flutter EXE is not a
standalone file. The distribution includes its project and third-party notices.

For a source-only Flutter debug session, pass explicit developer interpreter and
worker paths (development builds only):

```powershell
cd flutter_app
flutter run -d windows --dart-define=GALLERY_PYTHON=C:/path/to/python.exe --dart-define=GALLERY_WORKER=C:/path/to/repo/python_worker/gallery_worker.py
```

Release builds only use the bundled `backend/gallery_worker.exe` beside the app.

### Standalone EXE packaging

After the Flutter distribution has been built and validated, run
`python scripts/build_single_exe.py`. The resulting `dist_single/ExtendedGallery.exe`
contains the entire application and needs no adjacent data folders or Python install.
It extracts the bundled application to a private temporary directory, waits for the
Flutter app to exit, and removes that directory. First startup may take longer than
the unpacked ZIP version. The build checks the single-file launcher, the real Python
engine, the native window's large/small project icons, and temporary-file cleanup.

## Adding existing Python or future AI/data operations

Implement a named Python function or module and register a specific operation in
`GalleryWorker.dispatch`. Add a typed Dart method in `GalleryBackend` / `PythonBackend`
and a controller action that handles progress, errors and stale results. Keep
expensive calculations in the worker, validate inputs and bound result sizes.
Audit and pin any additional model/library licenses before distributing them.
No AI model, analytics or cloud API has been added by this integration.

## Licensing

The existing project `LICENSE` remains in force for original application code.
Flutter/Dart, Python, Pillow and other third-party components retain their own
licenses and independently granted rights. Their notices are included in the
distribution and accessible from the app's license dialog.
