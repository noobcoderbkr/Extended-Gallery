from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

from PIL import Image
from gallery_core import parse_interval_seconds

import gallery_app as gallery
from gallery_checks import wait_for_toolbar, wait_for_ui
from scripts import build_exe


class FolderTests(unittest.TestCase):
    def test_interval_rejects_nonfinite_values(self):
        self.assertEqual(parse_interval_seconds("nan"), gallery.DEFAULT_INTERVAL)
        self.assertEqual(parse_interval_seconds("inf"), gallery.DEFAULT_INTERVAL)
        self.assertEqual(parse_interval_seconds("-inf"), gallery.DEFAULT_INTERVAL)
        self.assertEqual(parse_interval_seconds("1.24"), 1.2)
        self.assertEqual(parse_interval_seconds("1.26"), 1.3)

    def test_deduplicate_before_applying_limit(self):
        folders = [Path(tempfile.gettempdir()) / f"gallery-{index}" for index in range(21)]
        expected = [folder.resolve() for folder in folders]
        self.assertEqual(gallery.normalize_folders([folders[0], *folders]), expected)

    def test_resolved_alias_is_not_counted_twice(self):
        folder = Path(tempfile.gettempdir()) / "gallery"
        self.assertEqual(gallery.normalize_folders([folder, folder / "child" / ".."]), [folder.resolve()])

    def test_optimized_diagnostics_detect_a_broken_parser(self):
        result = subprocess.run(
            [sys.executable, "-OO", "-c", "import gallery_app as a; a.parse_interval_seconds = lambda _: -999; a.self_test()"],
            cwd=Path(gallery.__file__).parent, capture_output=True, text=True,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("AssertionError", result.stderr)

    def test_diagnostic_failure_returns_error_and_report(self):
        with tempfile.TemporaryDirectory() as tmp:
            report = Path(tmp) / "result.json"
            with patch.object(sys, "argv", ["gallery_app.py", "--self-test", "--test-report", str(report)]), patch.object(gallery, "parse_interval_seconds", return_value=-999), patch.object(sys, "stderr"):
                self.assertEqual(gallery.main(), 1)
            self.assertEqual(json.loads(report.read_text(encoding="utf-8"))["status"], "error")

    def test_diagnostics_accept_noncanonical_temp_paths(self):
        runner = (
            "import sys, tempfile; "
            "tempfile.tempdir = sys.argv[1]; "
            "import gallery_app as app; "
            "sys.argv = ['gallery_app.py', sys.argv[2]]; "
            "raise SystemExit(app.main())"
        )
        with tempfile.TemporaryDirectory() as tmp:
            child = Path(tmp) / "alias"
            child.mkdir()
            alias = child / ".."
            for options in ([], ["-OO"]):
                for check in ("--self-test", "--smoke-test-gui"):
                    with self.subTest(options=options, check=check):
                        result = subprocess.run(
                            [sys.executable, "-B", *options, "-c", runner, str(alias), check],
                            cwd=Path(gallery.__file__).parent,
                            capture_output=True, text=True, timeout=30,
                        )
                        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)



class UIWaitTests(unittest.TestCase):
    def test_wait_returns_when_ui_is_already_ready(self):
        root = unittest.mock.Mock()
        with patch("gallery_checks.pump_events") as pump:
            wait_for_ui(root, lambda: True, "ready UI")
        root.update_idletasks.assert_called_once()
        pump.assert_not_called()

    def test_wait_processes_events_until_ui_is_ready(self):
        root = unittest.mock.Mock()
        ready = unittest.mock.Mock(side_effect=[False, False, True])
        with patch("gallery_checks.pump_events") as pump:
            wait_for_ui(root, ready, "delayed UI")
        self.assertEqual(pump.call_count, 2)
        self.assertEqual(root.update_idletasks.call_count, 3)

    def test_wait_times_out_instead_of_hiding_broken_ui(self):
        with (
            patch("gallery_checks.time.monotonic", side_effect=[0.0, 0.0, 5.0]),
            patch("gallery_checks.pump_events") as pump,
        ):
            with self.assertRaisesRegex(AssertionError, "Timed out waiting for missing toolbar"):
                wait_for_ui(unittest.mock.Mock(), lambda: False, "missing toolbar")
        pump.assert_called_once()

    def test_toolbar_timeout_reports_actual_window_constraints(self):
        app = unittest.mock.Mock()
        app.root.winfo_width.return_value = 1024
        app.root.winfo_geometry.return_value = "1024x700+0+0"
        app.root.maxsize.return_value = (1024, 700)
        app.status_bar.winfo_ismapped.return_value = True
        app.toolbar_widgets = ()
        with patch("gallery_checks.time.monotonic", side_effect=[0.0, 5.0]):
            with self.assertRaisesRegex(AssertionError, "Timed out waiting for toolbar layout") as error:
                wait_for_toolbar(app, 1100, 760)
        self.assertIn("actual window=1024x700+0+0", str(error.exception))
        self.assertIn("maximum=(1024, 700)", str(error.exception))

    def test_smoke_test_preserves_viewport_coverage_on_small_desktops(self):
        create_root = gallery.tk.Tk
        expected = [(720, 480), (1100, 760), (1366, 768)] * 2
        for maximum in ((1024, 700), (800, 600)):
            with self.subTest(maximum=maximum):
                checked_sizes = []

                def small_desktop_root():
                    root = create_root()
                    root.maxsize(*maximum)
                    return root

                def check_layout(app, width, height):
                    wait_for_toolbar(app, width, height)
                    checked_sizes.append((app.root.winfo_width(), app.root.winfo_height()))

                with (
                    patch.object(gallery.tk, "Tk", new=small_desktop_root),
                    patch("gallery_checks.wait_for_toolbar", side_effect=check_layout),
                ):
                    gallery.smoke_test_gui()
                self.assertEqual(checked_sizes, expected)


class GalleryTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.base = Path(self.temporary.name).resolve()
        gallery.configure_tk_library_paths()
        self.root = gallery.tk.Tk()
        self.root.withdraw()
        self.root.attributes("-alpha", 0.0)
        self.app = gallery.GalleryApp(self.root, settings_path=self.base / "settings.json", background_loading=False)
        self.callback_errors = []
        self.root.report_callback_exception = lambda *error: self.callback_errors.append(error)
        self.addCleanup(self.app.close)
        self.root.update_idletasks()
        self.root.update()
        warning_patch = patch.object(gallery.messagebox, "showwarning")
        info_patch = patch.object(gallery.messagebox, "showinfo")
        self.addCleanup(warning_patch.stop)
        self.addCleanup(info_patch.stop)
        self.warning = warning_patch.start()
        self.info = info_patch.start()

    def tearDown(self):
        self.assertEqual(self.callback_errors, [])

    def folder(self, name, names=("photo.png",)):
        folder = self.base / name
        folder.mkdir()
        for filename in names:
            Image.new("RGB", (32, 24), "#4080c0").save(folder / filename)
        return folder

    def test_loads_twenty_unique_folders(self):
        folders = [self.folder(str(index)) for index in range(21)]
        self.app.load_folders([folders[0], *folders])
        self.assertEqual(self.app.folders, folders)
        self.assertEqual(len(self.app.files), 21)
        self.assertEqual(len(set(self.app.files)), 21)

    def test_only_corrupt_images_stop_without_recursion_or_repeat_dialogs(self):
        folder = self.folder("broken", names=())
        for index in range(3):
            (folder / f"{index}.jpg").write_bytes(b"invalid image")
        self.app.load_folders([folder])
        self.assertIsNone(self.app.original_image)
        self.assertEqual(len(self.app.failed_files), 3)
        self.assertEqual(self.warning.call_count, 1)
        self.app.next_image()
        self.app.previous_image()
        self.app.toggle_slideshow()
        self.assertEqual(self.warning.call_count, 1)
        self.assertFalse(self.app.playing)
        self.assertIsNone(self.app.timer_id)
        self.assertEqual(str(self.app.play_button["state"]), "disabled")

    def test_skipping_corrupt_images_preserves_navigation_direction(self):
        folder = self.folder("mixed", names=("a.png", "c.png"))
        (folder / "b.png").write_bytes(b"invalid image")
        self.app.load_folders([folder])
        self.app.next_image()
        self.assertEqual(self.app.current_path().name, "c.png")
        self.app.previous_image()
        self.assertEqual(self.app.current_path().name, "a.png")
        self.assertEqual(self.warning.call_count, 1)

    def test_deleted_images_cancel_running_slideshow(self):
        folder = self.folder("deleted", names=("a.png", "b.png"))
        self.app.load_folders([folder])
        self.app.playing = True
        self.app._schedule_next()
        timer = self.app.timer_id
        for path in self.app.files:
            path.unlink()
        self.app.next_image()
        self.assertFalse(self.app.playing)
        self.assertIsNone(self.app.timer_id)
        self.assertNotIn(timer, self.root.tk.call("after", "info"))

    def test_reloading_retries_previously_corrupt_files(self):
        folder = self.folder("retry", names=())
        image = folder / "photo.png"
        image.write_bytes(b"invalid")
        self.app.load_folders([folder])
        Image.new("RGB", (32, 24), "green").save(image)
        self.app.load_folders([folder])
        self.assertEqual(self.app.failed_files, set())
        self.assertIsNotNone(self.app.original_image)

    def test_partial_folder_failure_keeps_readable_folders(self):
        good = self.folder("good")
        denied = self.folder("denied")
        read = gallery.list_images

        def scan(folder):
            if folder == denied:
                raise PermissionError("access denied")
            return read(folder)

        with patch.object(gallery, "list_images", side_effect=scan):
            self.app.load_folders([denied, good])
        self.assertEqual(self.app.folders, [good])
        self.assertEqual(len(self.app.files), 1)
        self.warning.assert_called_once()

    def test_total_folder_failure_preserves_previous_images(self):
        good = self.folder("existing")
        self.app.load_folders([good])
        previous = self.app.current_path()
        self.app.load_folders([self.base / "missing", previous])
        self.assertEqual(self.app.current_path(), previous)
        self.assertEqual(self.app.folders, [good])
        self.warning.assert_called_once()

    def test_folder_dialog_deduplicates_and_stops_at_twenty(self):
        folders = [self.folder(str(index)) for index in range(21)]
        with patch.object(gallery.filedialog, "askdirectory", side_effect=[str(folders[0]), *map(str, folders), ""]) as dialog, patch.object(gallery.messagebox, "askyesno", return_value=True):
            self.app.open_folder()
        self.assertEqual(self.app.folders, folders)
        self.assertEqual(dialog.call_count, 23)
        self.info.assert_called_once()

    def test_cancelling_first_dialog_keeps_existing_folder(self):
        folder = self.folder("existing")
        self.app.load_folders([folder])
        with patch.object(gallery.filedialog, "askdirectory", return_value=""):
            self.app.open_folder()
        self.assertEqual(self.app.folders, [folder])

    def test_editing_shortcuts_do_not_change_images(self):
        folder = self.folder("editing", names=("a.png", "b.png"))
        self.app.load_folders([folder])
        before = self.app.current_path()
        for key in ("Left", "Right", "space", "q", "o", "plus", "minus"):
            action = unittest.mock.Mock()
            event = SimpleNamespace(widget=self.app.interval_box, keysym=key)
            self.app._handle_shortcut(event, action)
            action.assert_not_called()
        self.assertEqual(self.app.current_path(), before)

    def test_button_space_is_not_invoked_twice(self):
        for widget in (self.app.play_button, self.app.random_button):
            action = unittest.mock.Mock()
            self.app._handle_shortcut(SimpleNamespace(widget=widget, keysym="space"), action)
            action.assert_not_called()

    def test_shortcuts_still_work_outside_inputs(self):
        action = unittest.mock.Mock()
        result = self.app._handle_shortcut(SimpleNamespace(widget=self.app.image_label, keysym="Left"), action)
        self.assertEqual(result, "break")
        action.assert_called_once()

    def test_narrow_toolbar_has_no_clipping_or_overlaps(self):
        self.root.deiconify()
        self.root.geometry("720x480")
        for playing in (False, True):
            self.app.playing = playing
            self.app._update_buttons()
            wait_for_toolbar(self.app, 720, 480)
            self.assertTrue(self.app.status_bar.winfo_ismapped())
            rectangles = []
            for widget in self.app.toolbar_widgets:
                self.assertTrue(widget.winfo_ismapped())
                self.assertGreaterEqual(widget.winfo_width(), widget.winfo_reqwidth())
                x, y = widget.winfo_x(), widget.winfo_y()
                right, bottom = x + widget.winfo_width(), y + widget.winfo_height()
                self.assertLessEqual(right, self.app.toolbar.winfo_width())
                self.assertLessEqual(bottom, self.app.toolbar.winfo_height())
                for left, top, old_right, old_bottom in rectangles:
                    self.assertTrue(right <= left or x >= old_right or bottom <= top or y >= old_bottom)
                rectangles.append((x, y, right, bottom))

    def test_hiding_controls_cancels_pending_callback(self):
        self.app.fullscreen = True
        self.app._schedule_hide_controls()
        timer = self.app.hide_id
        self.app.hide_controls()
        self.assertFalse(self.app.controls_visible)
        self.assertIsNone(self.app.hide_id)
        self.assertNotIn(timer, self.root.tk.call("after", "info"))

    def test_hiding_controls_while_editing_replaces_pending_callback(self):
        self.app.fullscreen = True
        self.app._schedule_hide_controls()
        timer = self.app.hide_id
        with patch.object(self.root, "focus_get", return_value=self.app.interval_box):
            self.app.hide_controls()
        self.assertTrue(self.app.controls_visible)
        self.assertNotEqual(self.app.hide_id, timer)
        pending = self.root.tk.call("after", "info")
        self.assertNotIn(timer, pending)
        self.assertIn(self.app.hide_id, pending)

    def test_render_exception_skips_file(self):
        folder = self.folder("render", names=("a.png", "b.png"))
        with patch.object(self.app, "render_current", side_effect=[gallery.tk.TclError("render failed"), None]):
            self.app.load_folders([folder])
        self.assertEqual(self.app.current_path().name, "b.png")
        self.assertIn(folder / "a.png", self.app.failed_files)

    def test_playback_errors_do_not_open_modal_warning(self):
        folder = self.folder("playback-errors", names=("a.png",))
        (folder / "b.jpg").write_bytes(b"not an image")
        self.app.load_folders([folder])
        self.app.playing = True
        self.app.next_image()
        self.warning.assert_not_called()

    def test_random_cycles_and_timer_replacement(self):
        self.app.load_folders([self.folder(str(index)) for index in range(5)])
        self.app.toggle_random()
        cycles = []
        for _ in range(3):
            cycle = []
            for _ in range(5):
                cycle.append(self.app.current_file_index())
                self.app.next_image()
            self.assertEqual(sorted(cycle), list(range(5)))
            if cycles:
                self.assertNotEqual(cycles[-1][-1], cycle[0])
            cycles.append(cycle)
        self.app.playing = True
        self.app._schedule_next()
        first = self.app.timer_id
        self.app.next_image()
        self.assertNotIn(first, self.root.tk.call("after", "info"))
        self.app.stop_slideshow()
        self.assertIsNone(self.app.timer_id)


class AsyncGalleryTests(unittest.TestCase):
    def test_async_load_is_polled_on_tk_thread(self):
        import time
        with tempfile.TemporaryDirectory() as tmp:
            root = gallery.tk.Tk()
            root.withdraw()
            app = gallery.GalleryApp(root, settings_path=Path(tmp) / "settings.json")
            try:
                folder = Path(tmp) / "images"
                folder.mkdir()
                Image.new("RGB", (4000, 3000), "navy").save(folder / "big.jpg")
                app.load_folders([folder])
                deadline = time.monotonic() + 12
                while app.photo is None and time.monotonic() < deadline:
                    root.update()
                    time.sleep(0.01)
                self.assertIsNotNone(app.photo)
                self.assertEqual(app.current_path(), (folder / "big.jpg").resolve())
                self.assertIsNone(app._image_future)
            finally:
                app.close()

    def test_async_decode_failure_skips_without_modal_during_playback(self):
        import time
        with tempfile.TemporaryDirectory() as tmp:
            root = gallery.tk.Tk()
            root.withdraw()
            app = gallery.GalleryApp(root, settings_path=Path(tmp) / "settings.json")
            try:
                folder = Path(tmp) / "images"
                folder.mkdir()
                (folder / "a.jpg").write_bytes(b"corrupted")
                Image.new("RGB", (32, 24), "green").save(folder / "b.png")
                app.playing = True
                with patch.object(gallery.messagebox, "showwarning") as warning:
                    app.load_folders([folder])
                    app.playing = True
                    deadline = time.monotonic() + 8
                    while app.photo is None and time.monotonic() < deadline:
                        root.update()
                        time.sleep(0.01)
                    self.assertIsNotNone(app.photo)
                    self.assertEqual(app.current_path(), (folder / "b.png").resolve())
                    warning.assert_not_called()
            finally:
                app.close()


class BuildTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.base = Path(self.temporary.name)
        root_patch = patch.object(build_exe, "PROJECT_ROOT", self.base)
        self.addCleanup(root_patch.stop)
        root_patch.start()

    def test_install_failure_stops_before_build(self):
        with patch.object(build_exe.subprocess, "run", side_effect=subprocess.CalledProcessError(7, "pip")) as run:
            with self.assertRaises(subprocess.CalledProcessError):
                build_exe.build()
        self.assertEqual(run.call_count, 1)

    def test_pyinstaller_failure_stops_before_diagnostics(self):
        with patch.object(build_exe.subprocess, "run", side_effect=[None, subprocess.CalledProcessError(9, "PyInstaller")]) as run:
            with self.assertRaises(subprocess.CalledProcessError):
                build_exe.build(skip_install=True)
        self.assertEqual(run.call_count, 2)

    def test_broken_tk_stops_before_packaging(self):
        with patch.object(build_exe.subprocess, "run", side_effect=subprocess.CalledProcessError(1, "smoke-test")) as run:
            with self.assertRaises(subprocess.CalledProcessError):
                build_exe.build(skip_install=True)
        self.assertEqual(run.call_count, 1)

    def test_missing_executable_is_a_failure(self):
        with patch.object(build_exe.subprocess, "run"):
            with self.assertRaisesRegex(RuntimeError, "missing"):
                build_exe.build(skip_install=True)

    def test_build_verifies_both_executable_reports(self):
        executable = self.base / "dist" / "GallerySlideshow.exe"
        executable.parent.mkdir()
        executable.touch()

        def run(command, **kwargs):
            if "--test-report" in command:
                report = Path(command[-1])
                report.write_text(json.dumps({"status": "ok", "check": command[1][2:]}), encoding="utf-8")

        with patch.object(build_exe.subprocess, "run", side_effect=run) as process:
            self.assertEqual(build_exe.build(skip_install=True), executable)
        self.assertEqual(process.call_count, 4)

    def test_missing_diagnostic_report_is_not_success(self):
        executable = self.base / "dist" / "GallerySlideshow.exe"
        executable.parent.mkdir()
        executable.touch()
        with patch.object(build_exe.subprocess, "run"):
            with self.assertRaises(FileNotFoundError):
                build_exe.build(skip_install=True)


if __name__ == "__main__":
    unittest.main()
