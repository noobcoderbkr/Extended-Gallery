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

## SR1 image context in 0.2.0

Open **SR1 automatic control** from the gallery menu. The analysis cards show
the nominal BPM and stroke endpoints within the selected range. Local WD Tagger
confidence scores weight posture, framing and motion cues, while the current
image and the next image are analyzed in the background. The selected limits
still control playback, and automatic movement stays off by default.

Set `WD_IMAGE_TAGGER_DIR` to the local WD Tagger folder containing
`tagger.py` and the `models` directory. Set
`WD_IMAGE_TAGGER_PYTHON` to the Python executable with the tagger's
dependencies. The optional Windows x64 Rust waveform library is included when
Cargo is available during the Flutter build.
