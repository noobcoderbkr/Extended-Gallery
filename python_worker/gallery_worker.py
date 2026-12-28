"""Local JSON-lines worker. Only named gallery operations are accepted."""
from __future__ import annotations

import base64
import io
import json
import math
import os
import stat
import sys
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent.parent
if not getattr(sys, "frozen", False):
    sys.path.insert(0, str(PROJECT_ROOT))

from PIL import Image, __version__ as pillow_version
from gallery_core import IMAGE_EXTENSIONS, normalize_folders
from gallery_i18n import LANGUAGES, load_language, save_language, settings_file
from gallery_images import prepare_image

MAX_REQUEST_BYTES = 262_144
MAX_VIEWPORT_SIDE = 4096
MAX_VIEWPORT_PIXELS = 8_294_400


class WorkerError(Exception):
    def __init__(self, code: str, message: str):
        self.code = code
        super().__init__(message)


def scan_folder(folder: Path) -> list[tuple[str, Path]]:
    """Read immediate children of a normalized folder in filename order."""
    photos = []
    with os.scandir(folder) as entries:
        for entry in entries:
            if Path(entry.name).suffix.lower() not in IMAGE_EXTENSIONS:
                continue
            if not entry.is_file():
                continue
            path = folder / entry.name
            try:
                # Windows returns attributes with the directory entry. Resolve
                # reparse points (including links) individually; ordinary
                # entries already have their canonical parent and actual name.
                is_alias = entry.is_symlink()
                if os.name == "nt" and not is_alias:
                    attributes = entry.stat(follow_symlinks=False).st_file_attributes
                    is_alias = bool(attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT)
                if is_alias:
                    path = path.resolve(strict=True)
            except OSError:
                continue
            photos.append((entry.name, path))
    return sorted(photos, key=lambda photo: photo[0].lower())


class GalleryWorker:
    def __init__(self, settings_path: Path | None = None):
        self.settings_path = settings_path or settings_file()
        self.allowed_files: set[Path] = set()

    def dispatch(self, method: str, params: dict) -> dict:
        if method == "ping":
            return {"protocol": 1, "python": sys.version.split()[0], "pillow": pillow_version,
                    "capabilities": ["scan", "render", "language", "tiff", "exif_orientation"]}
        if method == "scan":
            return self.scan(params)
        if method == "render":
            return self.render(params)
        if method == "load_settings":
            return {"language": load_language(self.settings_path)}
        if method == "save_settings":
            language = params.get("language")
            if language not in LANGUAGES:
                raise WorkerError("invalid_argument", "Unsupported language")
            save_language(self.settings_path, language)
            return {"language": language}
        if method == "shutdown":
            return {"stopping": True}
        raise WorkerError("unknown_method", "Unknown operation")

    def scan(self, params: dict) -> dict:
        names = params.get("folders")
        if not isinstance(names, list) or not names:
            raise WorkerError("invalid_argument", "Provide at least one folder")
        if any(not isinstance(name, str) or not name or len(name) > 32768 for name in names):
            raise WorkerError("invalid_argument", "Invalid folder path")
        folders = normalize_folders([Path(name) for name in names])
        files, readable, errors = [], [], []
        seen: set[Path] = set()
        for folder in folders:
            try:
                photos = scan_folder(folder)
            except OSError:
                errors.append({"folder": str(folder), "message": "Folder could not be read"})
                continue
            readable.append(str(folder))
            for name, resolved in photos:
                if resolved not in seen:
                    seen.add(resolved)
                    files.append({"path": str(resolved), "name": name})
        if not readable:
            raise WorkerError("no_readable_folders", "None of the selected folders could be read")
        self.allowed_files = seen
        return {"folders": readable, "files": files, "errors": errors}

    def render(self, params: dict) -> dict:
        name = params.get("path")
        if not isinstance(name, str):
            raise WorkerError("invalid_argument", "Invalid image path")
        try:
            path = Path(name).resolve(strict=True)
        except OSError as exc:
            raise WorkerError("image_unavailable", "Image is no longer available") from exc
        if path not in self.allowed_files:
            raise WorkerError("path_not_selected", "Image was not selected through the folder list")
        dimensions = []
        for key in ("width", "height"):
            value = params.get(key)
            if type(value) is not int or value < 1:
                raise WorkerError("invalid_argument", "Viewport dimensions must be positive integers")
            dimensions.append(min(value, MAX_VIEWPORT_SIDE))
        width, height = dimensions
        if width * height > MAX_VIEWPORT_PIXELS:
            scale = math.sqrt(MAX_VIEWPORT_PIXELS / (width * height))
            width, height = max(1, int(width * scale)), max(1, int(height * scale))
        try:
            image = prepare_image(path, (width, height))
            try:
                output = io.BytesIO()
                image.save(output, format="PNG", compress_level=1)
                return {"path": str(path), "width": image.width, "height": image.height,
                        "png": base64.b64encode(output.getvalue()).decode("ascii")}
            finally:
                image.close()
        except (OSError, ValueError, SyntaxError, MemoryError, Image.DecompressionBombError) as exc:
            raise WorkerError("image_decode_failed", "Image could not be decoded safely") from exc


def serve(worker: GalleryWorker, input_stream, output_stream) -> None:
    while True:
        line = input_stream.readline(MAX_REQUEST_BYTES + 1)
        if not line:
            return
        request_id = None
        method = None
        try:
            if len(line) > MAX_REQUEST_BYTES:
                # Drain this request before accepting the next one.
                while line and not line.endswith(b"\n"):
                    line = input_stream.readline(MAX_REQUEST_BYTES + 1)
                raise WorkerError("request_too_large", "Request exceeded the size limit")
            request = json.loads(line.decode("utf-8"))
            if not isinstance(request, dict) or type(request.get("id")) is not int:
                raise WorkerError("invalid_request", "Request must have an integer id")
            request_id = request["id"]
            method = request.get("method")
            params = request.get("params", {})
            if not isinstance(method, str) or not isinstance(params, dict):
                raise WorkerError("invalid_request", "Invalid operation or arguments")
            response = {"id": request_id, "ok": True, "result": worker.dispatch(method, params)}
        except WorkerError as exc:
            response = {"id": request_id, "ok": False, "error": {"code": exc.code, "message": str(exc)}}
        except (ValueError, UnicodeError):
            response = {"id": request_id, "ok": False, "error": {"code": "invalid_json", "message": "Invalid JSON request"}}
        except Exception:
            response = {"id": request_id, "ok": False, "error": {"code": "operation_failed", "message": "The operation failed"}}
        output_stream.write((json.dumps(response, ensure_ascii=False, separators=(",", ":")) + "\n").encode("utf-8"))
        output_stream.flush()
        if method == "shutdown" and response["ok"]:
            return


def main() -> int:
    try:
        serve(GalleryWorker(), sys.stdin.buffer, sys.stdout.buffer)
    except (BrokenPipeError, KeyboardInterrupt):
        return 0
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
