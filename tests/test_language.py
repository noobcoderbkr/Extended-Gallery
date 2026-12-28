from __future__ import annotations

import json
import string
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image

import gallery_app as gallery
from gallery_checks import wait_for_toolbar
from gallery_i18n import LANGUAGES, STRINGS, load_language, save_language


class TranslationTests(unittest.TestCase):
    def test_languages_have_matching_keys_and_placeholders(self):
        self.assertEqual(set(LANGUAGES), {"ko", "en"})
        self.assertEqual(set(STRINGS["ko"]), set(STRINGS["en"]))
        formatter = string.Formatter()
        for key in STRINGS["ko"]:
            fields = [
                {name for _, name, _, _ in formatter.parse(STRINGS[language][key]) if name is not None}
                for language in ("ko", "en")
            ]
            self.assertEqual(fields[0], fields[1], key)

    def test_invalid_preferences_fall_back_to_korean(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "settings.json"
            self.assertEqual(load_language(path), "ko")
            for content in ('not JSON', 'null', '[]', '{"language": "fr"}', '{"language": []}'):
                path.write_text(content, encoding="utf-8")
                self.assertEqual(load_language(path), "ko")

    def test_saving_language_preserves_other_settings(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "settings.json"
            path.write_text('{"other_setting": 42}', encoding="utf-8")
            save_language(path, "en")
            self.assertEqual(load_language(path), "en")
            self.assertEqual(json.loads(path.read_text(encoding="utf-8"))["other_setting"], 42)
            self.assertEqual(list(Path(tmp).iterdir()), [path])

    def test_failed_write_preserves_previous_preference(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "settings.json"
            save_language(path, "ko")
            with patch.object(Path, "replace", side_effect=PermissionError("read only")):
                with self.assertRaises(PermissionError):
                    save_language(path, "en")
            self.assertEqual(load_language(path), "ko")
            self.assertEqual(list(Path(tmp).iterdir()), [path])


class LanguageUITests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.base = Path(self.temporary.name).resolve()
        self.settings_path = self.base / "settings.json"
        self.callback_errors = []
        self.create_app()
        self.addCleanup(lambda: self.app.close())
        self.dialogs = {}
        for name in ("showwarning", "showinfo"):
            dialog_patch = patch.object(gallery.messagebox, name)
            self.addCleanup(dialog_patch.stop)
            self.dialogs[name] = dialog_patch.start()

    def create_app(self):
        gallery.configure_tk_library_paths()
        self.root = gallery.tk.Tk()
        self.root.withdraw()
        self.root.attributes("-alpha", 0.0)
        self.root.report_callback_exception = lambda *error: self.callback_errors.append(error)
        self.app = gallery.GalleryApp(self.root, settings_path=self.settings_path, background_loading=False)
        self.root.update_idletasks()
        self.root.update()

    def tearDown(self):
        self.assertEqual(self.callback_errors, [])

    def make_folder(self, name="photos", valid=True):
        folder = self.base / name
        folder.mkdir()
        if valid:
            Image.new("RGB", (60, 40), "#20a080").save(folder / "photo.png")
        return folder

    def test_menu_switches_both_directions(self):
        self.assertEqual(self.root.cget("menu"), str(self.app.menu_bar))
        self.assertEqual(self.app.menu_bar.entrycget("end", "label"), "Language")
        self.assertEqual(self.app.language_var.get(), "ko")
        self.app.language_menu.invoke(1)
        self.assertEqual(self.app.language_var.get(), "en")
        self.assertEqual(self.app.open_button.cget("text"), "Open Folders (O)")
        self.assertEqual(self.app.interval_label.cget("text"), "Seconds:")
        self.assertIn("Select photo folders", self.app.image_label.cget("text"))
        self.assertIn("Select photo folders", self.app.status_var.get())
        self.app.language_menu.invoke(0)
        self.assertEqual(self.app.language_var.get(), "ko")
        self.assertEqual(self.app.open_button.cget("text"), STRINGS["ko"]["open_folders"])

    def test_preference_restored_on_next_launch(self):
        self.app.set_language("en")
        self.app.close()
        self.create_app()
        self.assertEqual(self.app.language_var.get(), "en")
        self.assertEqual(self.app.quit_button.cget("text"), "Close (Q)")

    def test_playback_state_and_timer_are_preserved(self):
        self.app.load_folders([self.make_folder()])
        self.app.random_var.set(True)
        self.app.on_random_changed()
        self.app.interval_var.set("30")
        self.app.toggle_slideshow()
        self.app.hide_controls()
        snapshot = (list(self.app.files), list(self.app.order), self.app.position, self.app.timer_id, self.app.original_image)
        self.app.set_language("en")
        self.assertEqual(snapshot, (self.app.files, self.app.order, self.app.position, self.app.timer_id, self.app.original_image))
        self.assertTrue(self.app.playing)
        self.assertTrue(self.app.fullscreen)
        self.assertFalse(self.app.controls_visible)
        self.assertTrue(self.app.random_var.get())
        self.assertEqual(self.app.interval_var.get(), "30")
        self.assertEqual(self.app.play_button.cget("text"), "Pause (Space)")
        self.assertEqual(self.app.random_button.cget("text"), "Random ON (R)")
        self.assertIn("Playing | Random", self.app.status_var.get())

    def test_empty_and_unreadable_states_are_translated(self):
        empty = self.make_folder("empty", valid=False)
        self.app.load_folders([empty])
        self.app.set_language("en")
        self.assertEqual(self.app.image_label.cget("text"), STRINGS["en"]["no_images"])
        self.assertIn("0 images", self.app.status_var.get())
        broken = self.make_folder("broken", valid=False)
        (broken / "bad.jpg").write_bytes(b"invalid image")
        self.app.load_folders([broken])
        self.assertEqual(self.dialogs["showwarning"].call_args.args[0], "Images Skipped")
        self.assertIn("Skipped 1", self.dialogs["showwarning"].call_args.args[1])
        self.assertEqual(self.app.image_label.cget("text"), "No readable images are available.")
        self.app.set_language("ko")
        self.assertEqual(self.app.image_label.cget("text"), STRINGS["ko"]["unreadable_images"])

    def test_folder_dialogs_use_selected_language(self):
        folder = self.make_folder()
        self.app.set_language("en")
        with (
            patch.object(gallery.filedialog, "askdirectory", side_effect=[str(folder), str(folder), ""]) as picker,
            patch.object(gallery.messagebox, "askyesno", return_value=True) as question,
        ):
            self.app.open_folder()
        self.assertEqual(picker.call_args_list[0].kwargs["title"], "Select Photo Folder (1)")
        self.assertEqual(question.call_args.args[0], "Add Folder")
        self.assertEqual(self.dialogs["showinfo"].call_args.args[0], "Duplicate Folder")
        self.app.load_folders([self.base / "missing"])
        self.assertEqual(self.dialogs["showwarning"].call_args.args[0], "Cannot Read Folders")

    def test_save_failure_does_not_undo_language_switch(self):
        with patch.object(gallery, "save_language", side_effect=PermissionError("read only")):
            self.app.set_language("en")
        self.assertEqual(self.app.language_var.get(), "en")
        self.assertEqual(self.app.quit_button.cget("text"), "Close (Q)")
        self.assertEqual(self.dialogs["showwarning"].call_args.args[0], "Cannot Save Language")

    def test_both_languages_fit_narrow_window(self):
        self.root.deiconify()
        self.root.geometry("720x480")
        for language in ("en", "ko"):
            for playing in (False, True):
                self.app.playing = playing
                self.app.set_language(language)
                wait_for_toolbar(self.app, 720, 480)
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
                self.assertTrue(self.app.status_bar.winfo_ismapped())


if __name__ == "__main__":
    unittest.main()
