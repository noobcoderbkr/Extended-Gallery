from __future__ import annotations

import math
import random
from pathlib import Path


IMAGE_EXTENSIONS = {
    ".jpg",
    ".jpeg",
    ".png",
    ".bmp",
    ".gif",
    ".webp",
    ".tif",
    ".tiff",
}
DEFAULT_INTERVAL = 3.0
MIN_INTERVAL = 1.0
MAX_INTERVAL = 3600.0


def list_images(folder: Path) -> list[Path]:
    return sorted(
        (p for p in folder.iterdir() if p.is_file() and p.suffix.lower() in IMAGE_EXTENSIONS),
        key=lambda p: p.name.lower(),
    )


def normalize_folder(folder: Path) -> Path:
    try:
        return folder.resolve()
    except OSError:
        return folder.absolute()


def normalize_folders(folders: list[Path]) -> list[Path]:
    selected: list[Path] = []
    seen: set[Path] = set()
    for folder in folders:
        folder = normalize_folder(folder)
        if folder not in seen:
            selected.append(folder)
            seen.add(folder)
    return selected


def list_images_from_folders(folders: list[Path]) -> list[Path]:
    files: list[Path] = []
    for folder in normalize_folders(folders):
        files.extend(list_images(folder))
    return files


def parse_interval_seconds(text: str) -> float:
    try:
        value = float(text.strip())
    except ValueError:
        value = DEFAULT_INTERVAL
    if not math.isfinite(value):
        return DEFAULT_INTERVAL
    return round(max(MIN_INTERVAL, min(MAX_INTERVAL, value)), 1)


def format_interval(value: float) -> str:
    return str(int(value)) if value.is_integer() else f"{value:.1f}".rstrip("0").rstrip(".")


def build_order(
    count: int,
    random_mode: bool,
    current_index: int = 0,
    rng: random.Random | None = None,
) -> tuple[list[int], int]:
    if count <= 0:
        return [], -1

    current_index = max(0, min(current_index, count - 1))
    order = list(range(count))
    if random_mode:
        (rng or random).shuffle(order)
        order.remove(current_index)
        order.insert(0, current_index)
        return order, 0
    return order, current_index


