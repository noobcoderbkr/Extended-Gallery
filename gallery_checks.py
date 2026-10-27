from __future__ import annotations

import random
import sys
import tempfile
import time
from collections.abc import Callable
from pathlib import Path
from types import ModuleType

from PIL import Image

from gallery_i18n import load_language, translate


def require(condition: bool, message: str) -> None:
    # These checks also run in optimized, windowed executables.
    if not condition:
        raise AssertionError(message)


def run_self_test(app: ModuleType) -> None:
    require(translate("en", "close") == "Close (Q)", "English translations must be bundled")
    for text, expected in [("0", app.MIN_INTERVAL), ("2.5", 2.5), ("bad", app.DEFAULT_INTERVAL), ("99999", app.MAX_INTERVAL)]:
        require(app.parse_interval_seconds(text) == expected, f"Invalid interval result for {text!r}")
    require(app.format_interval(3.0) == "3", "Integer interval formatting")
    require(app.format_interval(2.5) == "2.5", "Decimal interval formatting")
    require(app.build_order(4, False, 2) == ([0, 1, 2, 3], 2), "Sequential order")
    if sys.platform.startswith("win"):
        require(app.format_tcl_path(Path("C:/tmp/tcl")) == "//?/C:/tmp/tcl", "Frozen Tcl path")
    order, position = app.build_order(5, True, 3, random.Random(7))
    require(position == 0 and order[0] == 3, "Random order must retain the current image")
    require(sorted(order) == list(range(5)), "Random order must contain every image once")

    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        Image.new("RGB", (24, 16), "#e44").save(folder / "b.JPG")
        Image.new("RGB", (16, 24), "#44e").save(folder / "a.png")
        (folder / "note.txt").write_text("ignore", encoding="utf-8")
        extra = folder / "extra"
        extra.mkdir()
        Image.new("RGB", (20, 20), "#4e4").save(extra / "c.bmp")
        require([p.name for p in app.list_images(folder)] == ["a.png", "b.JPG"], "Image filtering and sorting")
        require(
            [p.name for p in app.list_images_from_folders([extra, extra, folder])] == ["c.bmp", "a.png", "b.JPG"],
            "Folders must be deduplicated without changing their order",
        )
        folders = [folder / str(index) for index in range(21)]
        expected = [path.resolve() for path in folders]
        require(app.normalize_folders([folders[0], *folders]) == expected, "Keep all unique folders")
    print("self-test OK")


def pump_events(root) -> None:
    root.after(100, root.quit)
    root.mainloop()


def wait_for_ui(root, ready: Callable[[], bool], description: str, timeout: float = 5.0) -> None:
    # Window-manager events can arrive after the first event-loop cycle on CI.
    deadline = time.monotonic() + timeout
    while True:
        root.update_idletasks()
        if ready():
            return
        require(time.monotonic() < deadline, f"Timed out waiting for {description}")
        pump_events(root)


def wait_for_toolbar(app, width: int, height: int) -> None:
    def ready() -> bool:
        return (
            app.root.winfo_width() == width
            and app.root.winfo_height() == height
            and app.status_bar.winfo_ismapped()
            and all(
                widget.winfo_ismapped()
                and widget.winfo_width() >= widget.winfo_reqwidth()
                and widget.winfo_height() >= widget.winfo_reqheight()
                for widget in app.toolbar_widgets
            )
        )

    try:
        wait_for_ui(app.root, ready, f"toolbar layout at {width}x{height}")
    except AssertionError as exc:
        widgets = [
            f"{widget}: mapped={widget.winfo_ismapped()}, "
            f"size={widget.winfo_width()}x{widget.winfo_height()}, "
            f"requested={widget.winfo_reqwidth()}x{widget.winfo_reqheight()}"
            for widget in app.toolbar_widgets
        ]
        raise AssertionError(
            f"{exc}; actual window={app.root.winfo_geometry()}, "
            f"maximum={app.root.maxsize()}, "
            f"status mapped={app.status_bar.winfo_ismapped()}; "
            + "; ".join(widgets)
        ) from exc


def run_gui_smoke_test(module: ModuleType) -> None:
    module.configure_tk_library_paths()
    window_sizes = ((720, 480), (1100, 760), (1366, 768))
    with tempfile.TemporaryDirectory() as tmp:
        folders = []
        for index in range(5):
            folder = Path(tmp) / str(index)
            folder.mkdir()
            Image.new("RGB", (320, 180), (index * 40, 100, 180)).save(folder / "photo.png")
            folders.append(folder)

        root = module.tk.Tk()
        root.attributes("-alpha", 0.0)
        settings_path = Path(tmp) / "settings.json"
        app = module.GalleryApp(root, settings_path=settings_path, background_loading=False)
        callback_errors = []
        root.report_callback_exception = lambda *error: callback_errors.append(error)
        try:
            # Tk's default maximum depends on the desktop, which can be small on CI.
            max_width, max_height = root.maxsize()
            root.maxsize(
                max(max_width, root.winfo_screenwidth(), max(width for width, _ in window_sizes)),
                max(max_height, root.winfo_screenheight(), max(height for _, height in window_sizes)),
            )
            pump_events(root)
            app.load_folders([folders[0], *folders])
            require(app.folders == [folder.resolve() for folder in folders], "Load all five unique folders")
            require(len(app.files) == 5, "Load all five images")
            for menu_index, language in enumerate(("ko", "en")):
                app.language_menu.invoke(menu_index)
                require(app.language_var.get() == language, "Language menu must switch the interface")
                require(load_language(settings_path) == language, "Language preference must be saved")
                for width, height in window_sizes:
                    root.geometry(f"{width}x{height}")
                    wait_for_toolbar(app, width, height)
                    for widget in app.toolbar_widgets:
                        require(bool(widget.winfo_ismapped()), f"Hidden toolbar widget: {widget}")
                        require(widget.winfo_width() >= widget.winfo_reqwidth(), f"Clipped toolbar widget: {widget}")
                        require(widget.winfo_x() + widget.winfo_width() <= app.toolbar.winfo_width(), "Toolbar overflow")
                    wait_for_ui(root, lambda: app.photo is not None and app.photo.width() > 1, "image rendering")
                    require(bool(app.status_bar.winfo_ismapped()), "Status bar must remain visible")
            app.interval_var.set("1")
            app.toggle_random()
            require(app.random_var.get(), "Random toggle")
            app.next_image()
            app.toggle_slideshow()
            pump_events(root)
            require(app.playing and app.fullscreen, "Slideshow must enter fullscreen")
            timer = app.timer_id
            current = app.current_path()
            app.language_menu.invoke(0)
            require(app.playing and app.timer_id == timer and app.current_path() == current, "Language switch must preserve playback")
            app.hide_controls()
            require(not app.controls_visible, "Fullscreen controls must hide")
            app.leave_fullscreen()
            app.stop_slideshow()
            pump_events(root)
            require(app.controls_visible and app.timer_id is None, "Restore controls and stop playback")
            require(not callback_errors, f"Tk callback errors: {callback_errors}")
        finally:
            app.close()
    print("gui smoke OK")
