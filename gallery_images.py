from __future__ import annotations

from concurrent.futures import Future, ThreadPoolExecutor
from pathlib import Path

from PIL import Image, ImageOps


# Avoid decoding unreasonably large/corrupt images into hundreds of megabytes.
MAX_SOURCE_PIXELS = 100_000_000


def prepare_image(path: Path, viewport: tuple[int, int]) -> Image.Image:
    """Decode, orient and downsample off the Tk event thread.

    This function contains no Tk calls and can safely run in a worker thread.
    Only the viewport-sized result is transferred back to the GUI.
    """
    width, height = (max(1, int(dimension)) for dimension in viewport)
    with Image.open(path) as source:
        if source.width * source.height > MAX_SOURCE_PIXELS:
            raise ValueError("Image dimensions exceed the safe pixel limit")
        # JPEG draft mode can reduce memory use before full decoding.
        source.draft("RGB", (width, height))
        image = ImageOps.exif_transpose(source)
        image.thumbnail((width, height), Image.Resampling.LANCZOS, reducing_gap=3.0)
        if image.mode not in ("RGB", "RGBA"):
            image = image.convert("RGBA")
        image.load()
        return image.copy()


class ImageProcessor:
    """Owns background PIL work; Tk image objects are never created here."""

    def __init__(self) -> None:
        self._executor = ThreadPoolExecutor(max_workers=1, thread_name_prefix="gallery-images")

    def submit(self, path: Path, viewport: tuple[int, int]) -> Future[Image.Image]:
        return self._executor.submit(prepare_image, path, viewport)

    def close(self) -> None:
        self._executor.shutdown(wait=False, cancel_futures=True)
