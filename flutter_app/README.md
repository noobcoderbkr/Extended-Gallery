# Extended Gallery — Flutter UI

A Windows photo viewer using the existing local Python/Pillow image pipeline.

## Getting Started

Run `python scripts/build_flutter.py` from the repository root to build the
complete Flutter application and bundled Python worker. Flutter 3.47.8, Python
3.13 x64 and Visual Studio C++ tools are required for development. End users do
not need Python installed.

See [architecture and build instructions](../docs/FLUTTER_PYTHON.md).

The release app uses only its bundled `backend/gallery_worker.exe`. Keep the
entire distribution together. Flutter owns the UI and slideshow state; the
Python worker imports the existing image pipeline and communicates over local
stdio pipes. No HTTP service or Python installation is needed by end users.
