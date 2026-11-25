from __future__ import annotations

import base64
import io
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from PIL import Image
from python_worker.gallery_worker import GalleryWorker, WorkerError, serve


class WorkerTests(unittest.TestCase):
    def test_many_folders_are_loaded_without_truncation(self):
        with tempfile.TemporaryDirectory() as temporary:
            folders = [Path(temporary) / str(index) for index in range(45)]
            for folder in folders:
                folder.mkdir()
                Image.new('RGB', (8, 8), 'red').save(folder / 'photo.png')
            worker = GalleryWorker(Path(temporary) / 'settings.json')
            selected = worker.scan({'folders': [str(folder) for folder in folders]})
            self.assertEqual(len(selected['folders']), 45)
            self.assertEqual(len(selected['files']), 45)
            last = selected['files'][-1]['path']
            self.assertEqual(worker.render({'path': last, 'width': 8, 'height': 8})['width'], 8)

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.worker = GalleryWorker(self.root / "settings.json")

    def select(self, *folders):
        return self.worker.dispatch("scan", {"folders": [str(folder) for folder in folders]})

    def test_scan_keeps_sorted_photo_names_and_ignores_non_images(self):
        folder = self.root / "사진 폴더"
        folder.mkdir()
        for name in ("Z.JPG", "a.PNG", "notes.txt"):
            (folder / name).touch()
        nested = folder / "nested.jpg"
        nested.mkdir()
        (nested / "hidden.jpg").touch()
        (folder / ".jpg").touch()
        result = self.select(folder, self.root / "missing")
        self.assertEqual([entry["name"] for entry in result["files"]], ["a.PNG", "Z.JPG"])
        self.assertEqual(result["files"][0]["path"], str((folder / "a.PNG").resolve()))
        self.assertEqual(len(result["errors"]), 1)

    def test_scan_resolves_file_links_and_deduplicates_their_targets(self):
        image = self.root / "original.png"
        Image.new("RGB", (8, 8)).save(image)
        try:
            (self.root / "alias.png").symlink_to(image)
            (self.root / "broken.png").symlink_to(self.root / "missing")
        except OSError as exc:
            self.skipTest(f"Creating file links is unavailable: {exc}")
        selected = self.select(self.root)
        self.assertEqual(selected["files"], [{"path": str(image.resolve()), "name": "alias.png"}])
        self.assertEqual(self.worker.render({
            "path": selected["files"][0]["path"], "width": 8, "height": 8,
        })["width"], 8)

    def test_render_requires_explicit_folder_selection(self):
        image = self.root / "photo.png"
        Image.new("RGB", (4, 6), "red").save(image)
        with self.assertRaisesRegex(WorkerError, "not selected"):
            self.worker.render({"path": str(image), "width": 50, "height": 50})

    def test_tiff_first_page_and_downsampling_use_existing_python_pipeline(self):
        image = self.root / "photo.tiff"
        Image.new("RGB", (400, 200), "red").save(image, save_all=True, append_images=[Image.new("RGB", (400, 200), "blue")])
        self.select(self.root)
        result = self.worker.render({"path": str(image), "width": 80, "height": 80})
        with Image.open(io.BytesIO(base64.b64decode(result["png"]))) as decoded:
            self.assertEqual(decoded.size, (80, 40))
            self.assertEqual(decoded.getpixel((0, 0)), (255, 0, 0))

    def test_jpeg_orientation_is_applied(self):
        image = self.root / "rotated.jpg"
        exif = Image.Exif()
        exif[274] = 6
        Image.new("RGB", (80, 40), "red").save(image, exif=exif)
        self.select(self.root)
        result = self.worker.render({"path": str(image), "width": 100, "height": 100})
        self.assertEqual((result["width"], result["height"]), (40, 80))

    def test_failed_folder_scan_does_not_replace_previous_authorization(self):
        image = self.root / "photo.png"
        Image.new("RGB", (8, 8)).save(image)
        self.select(self.root)
        with self.assertRaises(WorkerError):
            self.select(self.root / "missing")
        self.assertEqual(self.worker.render({"path": str(image), "width": 8, "height": 8})["width"], 8)

    def test_new_selection_revokes_previous_files(self):
        first, second = self.root / "a", self.root / "b"
        first.mkdir(); second.mkdir()
        image = first / "photo.png"
        Image.new("RGB", (8, 8)).save(image)
        self.select(first)
        self.select(second)
        with self.assertRaises(WorkerError):
            self.worker.render({"path": str(image), "width": 8, "height": 8})

    def test_corrupt_image_is_reported_without_crashing_worker(self):
        (self.root / "broken.png").write_bytes(b"not a PNG")
        selected = self.select(self.root)
        with self.assertRaises(WorkerError) as error:
            self.worker.render({"path": selected["files"][0]["path"], "width": 50, "height": 50})
        self.assertEqual(error.exception.code, "image_decode_failed")
        self.assertEqual(self.worker.dispatch("ping", {})["protocol"], 1)

    def test_viewport_and_methods_are_validated(self):
        with self.assertRaises(WorkerError):
            self.worker.dispatch("execute", {"code": "print('unsafe')"})
        image = self.root / "photo.png"
        Image.new("RGB", (8, 8)).save(image)
        self.select(self.root)
        for invalid in (-1, 0, True, "100"):
            with self.subTest(invalid=invalid), self.assertRaises(WorkerError):
                self.worker.render({"path": str(image), "width": invalid, "height": 8})

    def test_protocol_recovers_from_malformed_input_and_stops_at_shutdown(self):
        requests = b'not json\n' + json.dumps({"id": 1, "method": "ping"}).encode() + b'\n' + json.dumps({"id": 2, "method": "shutdown"}).encode() + b'\n'
        output = io.BytesIO()
        serve(self.worker, io.BytesIO(requests), output)
        replies = [json.loads(line) for line in output.getvalue().splitlines()]
        self.assertFalse(replies[0]["ok"])
        self.assertEqual(replies[1]["result"]["protocol"], 1)
        self.assertTrue(replies[2]["result"]["stopping"])

    def test_real_process_uses_utf8_json_and_exits_at_eof(self):
        request = json.dumps({"id": 4, "method": "ping"}).encode() + b'\n'
        script = Path(__file__).resolve().parents[1] / "python_worker/gallery_worker.py"
        result = subprocess.run([sys.executable, str(script)], input=request, capture_output=True, timeout=15)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["id"], 4)


if __name__ == "__main__":
    unittest.main()
