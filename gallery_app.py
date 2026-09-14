from __future__ import annotations

import random
import os
import sys
import tempfile
from pathlib import Path
from tkinter import filedialog, messagebox
import tkinter as tk

from PIL import Image, ImageOps, ImageTk


APP_TITLE = "Python Gallery Slideshow"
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
MAX_FOLDERS = 5


def format_tcl_path(path: Path) -> str:
    text = str(path).replace("\\", "/")
    if sys.platform.startswith("win") and len(text) >= 2 and text[1] == ":":
        return f"//?/{text}"
    return text


def configure_tk_library_paths() -> None:
    meipass = getattr(sys, "_MEIPASS", None)
    if not meipass:
        return

    base = Path(meipass)
    for env_name, folder_name in (("TCL_LIBRARY", "_tcl_data"), ("TK_LIBRARY", "_tk_data")):
        folder = base / folder_name
        if folder.is_dir():
            os.environ[env_name] = format_tcl_path(folder)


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


def list_images_from_folders(folders: list[Path]) -> list[Path]:
    files: list[Path] = []
    for folder in folders:
        files.extend(list_images(folder))
    return files


def parse_interval_seconds(text: str) -> float:
    try:
        value = float(text.strip())
    except ValueError:
        value = DEFAULT_INTERVAL
    return max(MIN_INTERVAL, min(MAX_INTERVAL, value))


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


class GalleryApp:
    def __init__(self, root: tk.Tk) -> None:
        self.root = root
        self.root.title(APP_TITLE)
        self.root.geometry("1100x760")
        self.root.minsize(720, 480)
        self.root.configure(bg="#0d0f14")

        self.folders: list[Path] = []
        self.files: list[Path] = []
        self.order: list[int] = []
        self.position = -1
        self.original_image: Image.Image | None = None
        self.photo: ImageTk.PhotoImage | None = None
        self.playing = False
        self.fullscreen = False
        self.controls_visible = True
        self.timer_id: str | None = None
        self.hide_id: str | None = None
        self.resize_id: str | None = None

        self.random_var = tk.BooleanVar(value=False)
        self.interval_var = tk.StringVar(value=format_interval(DEFAULT_INTERVAL))
        self.status_var = tk.StringVar(value="폴더를 최대 5개까지 선택하세요. 단축키: O")

        self._build_ui()
        self._bind_keys()
        self._update_buttons()

    def _build_ui(self) -> None:
        button_style = {
            "bg": "#202633",
            "fg": "#f4f7fb",
            "activebackground": "#31415f",
            "activeforeground": "#ffffff",
            "relief": tk.FLAT,
            "padx": 10,
            "pady": 7,
            "bd": 0,
            "font": ("Malgun Gothic", 10),
        }
        toggle_style = button_style | {"selectcolor": "#3a6ff7", "indicatoron": False}

        self.toolbar = tk.Frame(self.root, bg="#111722", padx=8, pady=8)
        self.toolbar.pack(side=tk.TOP, fill=tk.X)

        self.open_button = tk.Button(self.toolbar, text="폴더 열기 (최대 5, O)", command=self.open_folder, **button_style)
        self.prev_button = tk.Button(self.toolbar, text="이전 (←)", command=self.previous_image, **button_style)
        self.play_button = tk.Button(self.toolbar, text="시작 (Space)", command=self.toggle_slideshow, **button_style)
        self.stop_button = tk.Button(self.toolbar, text="정지 (S)", command=self.stop_slideshow, **button_style)
        self.next_button = tk.Button(self.toolbar, text="다음 (→)", command=self.next_image, **button_style)
        self.random_button = tk.Checkbutton(
            self.toolbar,
            text="랜덤 OFF (R)",
            variable=self.random_var,
            command=self.on_random_changed,
            **toggle_style,
        )
        self.fullscreen_button = tk.Button(
            self.toolbar,
            text="전체화면 (F/Esc)",
            command=self.toggle_fullscreen,
            **button_style,
        )

        for widget in (
            self.open_button,
            self.prev_button,
            self.play_button,
            self.stop_button,
            self.next_button,
            self.random_button,
            self.fullscreen_button,
        ):
            widget.pack(side=tk.LEFT, padx=3)

        tk.Label(
            self.toolbar,
            text="초:",
            bg="#111722",
            fg="#b7c1d2",
            font=("Malgun Gothic", 10),
        ).pack(side=tk.LEFT, padx=(12, 3))

        self.minus_button = tk.Button(self.toolbar, text="-", width=3, command=lambda: self.adjust_interval(-1), **button_style)
        self.interval_box = tk.Spinbox(
            self.toolbar,
            from_=MIN_INTERVAL,
            to=MAX_INTERVAL,
            increment=1,
            width=6,
            textvariable=self.interval_var,
            command=self._normalize_interval,
            bg="#f8fbff",
            fg="#10131a",
            buttonbackground="#d8e2f4",
            font=("Malgun Gothic", 10),
            relief=tk.FLAT,
        )
        self.plus_button = tk.Button(self.toolbar, text="+", width=3, command=lambda: self.adjust_interval(1), **button_style)
        self.minus_button.pack(side=tk.LEFT, padx=(3, 2))
        self.interval_box.pack(side=tk.LEFT)
        self.plus_button.pack(side=tk.LEFT, padx=(2, 3))

        self.quit_button = tk.Button(self.toolbar, text="닫기 (Q)", command=self.close, **button_style)
        self.quit_button.pack(side=tk.RIGHT, padx=3)

        self.image_label = tk.Label(
            self.root,
            bg="#080a0f",
            fg="#d9e2f1",
            text="사진 폴더를 선택하세요\n최대 5개",
            font=("Malgun Gothic", 18),
            compound=tk.CENTER,
        )
        self.image_label.pack(side=tk.TOP, fill=tk.BOTH, expand=True)
        self.image_label.bind("<Configure>", lambda _event: self.queue_render())

        self.status_bar = tk.Label(
            self.root,
            textvariable=self.status_var,
            anchor=tk.W,
            bg="#111722",
            fg="#b7c1d2",
            padx=10,
            pady=6,
            font=("Malgun Gothic", 9),
        )
        self.status_bar.pack(side=tk.BOTTOM, fill=tk.X)

    def _bind_keys(self) -> None:
        bindings = {
            "<o>": self.open_folder,
            "<O>": self.open_folder,
            "<Left>": self.previous_image,
            "<Right>": self.next_image,
            "<space>": self.toggle_slideshow,
            "<s>": self.stop_slideshow,
            "<S>": self.stop_slideshow,
            "<r>": self.toggle_random,
            "<R>": self.toggle_random,
            "<f>": self.toggle_fullscreen,
            "<F>": self.toggle_fullscreen,
            "<Escape>": self.toggle_fullscreen,
            "<plus>": lambda: self.adjust_interval(1),
            "<KP_Add>": lambda: self.adjust_interval(1),
            "<minus>": lambda: self.adjust_interval(-1),
            "<KP_Subtract>": lambda: self.adjust_interval(-1),
            "<q>": self.close,
            "<Q>": self.close,
        }
        for key, action in bindings.items():
            self.root.bind(key, lambda _event, fn=action: fn())
        self.root.bind("<Motion>", lambda _event: self.on_mouse_motion())
        self.root.protocol("WM_DELETE_WINDOW", self.close)

    def open_folder(self) -> None:
        selected_folders: list[Path] = []
        selected_keys: set[Path] = set()
        initial_dir = str(self.folders[-1]) if self.folders else None

        while len(selected_folders) < MAX_FOLDERS:
            dialog_options = {"title": f"사진 폴더 선택 ({len(selected_folders) + 1}/{MAX_FOLDERS})"}
            if initial_dir:
                dialog_options["initialdir"] = initial_dir

            selected = filedialog.askdirectory(**dialog_options)
            if not selected:
                break

            folder = normalize_folder(Path(selected))
            if folder in selected_keys:
                messagebox.showinfo("중복 폴더", "이미 선택한 폴더입니다.")
                initial_dir = str(folder)
                continue

            selected_folders.append(folder)
            selected_keys.add(folder)
            initial_dir = str(folder)

            if len(selected_folders) >= MAX_FOLDERS:
                break
            if not messagebox.askyesno(
                "폴더 추가",
                f"다른 폴더도 추가할까요?\n({len(selected_folders)}/{MAX_FOLDERS}개 선택됨)",
            ):
                break

        if selected_folders:
            self.load_folders(selected_folders)

    def load_folder(self, folder: Path) -> None:
        self.load_folders([folder])

    def load_folders(self, folders: list[Path]) -> None:
        folders = [normalize_folder(folder) for folder in folders if folder.is_dir()][:MAX_FOLDERS]
        files = list_images_from_folders(folders)
        self.stop_slideshow(leave_fullscreen=False)
        self.folders = folders
        self.files = files
        current_index = 0 if files else -1
        self.order, self.position = build_order(len(files), self.random_var.get(), current_index)
        if files:
            self.show_current()
        else:
            self.original_image = None
            self.photo = None
            self.image_label.configure(image="", text="선택한 폴더에는 지원되는 이미지가 없습니다.")
            messagebox.showinfo("이미지 없음", "선택한 폴더에서 지원되는 이미지 파일을 찾지 못했습니다.")
        self._update_status()
        self._update_buttons()

    def current_file_index(self) -> int:
        if not self.order or self.position < 0:
            return -1
        return self.order[self.position]

    def current_path(self) -> Path | None:
        index = self.current_file_index()
        if index < 0 or index >= len(self.files):
            return None
        return self.files[index]

    def show_current(self) -> None:
        path = self.current_path()
        if path is None:
            return
        try:
            with Image.open(path) as image:
                self.original_image = ImageOps.exif_transpose(image).copy()
        except Exception as exc:
            messagebox.showerror("이미지 열기 실패", f"{path.name}\n\n{exc}")
            self.next_image()
            return
        self.render_current()
        self._update_status()

    def queue_render(self) -> None:
        if self.resize_id:
            self.root.after_cancel(self.resize_id)
        self.resize_id = self.root.after(60, self.render_current)

    def render_current(self) -> None:
        self.resize_id = None
        if self.original_image is None:
            return

        width = max(1, self.image_label.winfo_width())
        height = max(1, self.image_label.winfo_height())
        fitted = ImageOps.contain(self.original_image, (width, height), Image.Resampling.LANCZOS)
        if fitted.mode not in ("RGB", "RGBA"):
            fitted = fitted.convert("RGBA")
        self.photo = ImageTk.PhotoImage(fitted)
        self.image_label.configure(image=self.photo, text="")

    def toggle_slideshow(self) -> None:
        if self.playing:
            self.pause_slideshow()
            return
        if not self.files:
            self.open_folder()
            if not self.files:
                return
        self.playing = True
        self.enter_fullscreen()
        self._schedule_next()
        self._update_buttons()
        self._update_status()

    def pause_slideshow(self) -> None:
        self.playing = False
        self._cancel_timer()
        self._update_buttons()
        self._update_status()

    def stop_slideshow(self, leave_fullscreen: bool = False) -> None:
        self.playing = False
        self._cancel_timer()
        if leave_fullscreen and self.fullscreen:
            self.leave_fullscreen()
        self._update_buttons()
        self._update_status()

    def next_image(self) -> None:
        self._step(1)

    def previous_image(self) -> None:
        self._step(-1)

    def _step(self, direction: int) -> None:
        if not self.files:
            return
        count = len(self.files)
        if count == 1:
            self.position = 0
        elif direction > 0:
            if self.position < len(self.order) - 1:
                self.position += 1
            elif self.random_var.get():
                current = self.current_file_index()
                self.order = list(range(count))
                random.shuffle(self.order)
                if self.order[0] == current:
                    self.order[0], self.order[1] = self.order[1], self.order[0]
                self.position = 0
            else:
                self.position = 0
        else:
            self.position = self.position - 1 if self.position > 0 else len(self.order) - 1
        self.show_current()
        if self.playing:
            self._schedule_next()

    def toggle_random(self) -> None:
        self.random_var.set(not self.random_var.get())
        self.on_random_changed()

    def on_random_changed(self) -> None:
        current = self.current_file_index()
        if current < 0:
            current = 0
        self.order, self.position = build_order(len(self.files), self.random_var.get(), current)
        self._update_buttons()
        self._update_status()

    def toggle_fullscreen(self) -> None:
        if self.fullscreen:
            self.leave_fullscreen()
        else:
            self.enter_fullscreen()

    def enter_fullscreen(self) -> None:
        self.fullscreen = True
        self.root.attributes("-fullscreen", True)
        self.show_controls()
        self._schedule_hide_controls()
        self._update_buttons()

    def leave_fullscreen(self) -> None:
        self.fullscreen = False
        self.root.attributes("-fullscreen", False)
        self.show_controls()
        if self.hide_id:
            self.root.after_cancel(self.hide_id)
            self.hide_id = None
        self._update_buttons()

    def show_controls(self) -> None:
        if self.controls_visible:
            return
        self.toolbar.pack(side=tk.TOP, fill=tk.X, before=self.image_label)
        self.status_bar.pack(side=tk.BOTTOM, fill=tk.X)
        self.controls_visible = True

    def hide_controls(self) -> None:
        if not self.fullscreen:
            return
        self.toolbar.pack_forget()
        self.status_bar.pack_forget()
        self.controls_visible = False
        self.hide_id = None

    def on_mouse_motion(self) -> None:
        if not self.fullscreen:
            return
        self.show_controls()
        self._schedule_hide_controls()

    def _schedule_hide_controls(self) -> None:
        if self.hide_id:
            self.root.after_cancel(self.hide_id)
        self.hide_id = self.root.after(1000, self.hide_controls)

    def _schedule_next(self) -> None:
        self._cancel_timer()
        delay_ms = int(self._read_interval() * 1000)
        self.timer_id = self.root.after(delay_ms, self._slideshow_tick)

    def _slideshow_tick(self) -> None:
        self.timer_id = None
        if self.playing:
            self._step(1)

    def _cancel_timer(self) -> None:
        if self.timer_id:
            self.root.after_cancel(self.timer_id)
            self.timer_id = None

    def _normalize_interval(self) -> float:
        value = self._read_interval()
        self._update_status()
        if self.playing:
            self._schedule_next()
        return value

    def _read_interval(self) -> float:
        value = parse_interval_seconds(self.interval_var.get())
        self.interval_var.set(format_interval(value))
        return value

    def adjust_interval(self, delta: int) -> None:
        value = parse_interval_seconds(self.interval_var.get()) + delta
        value = max(MIN_INTERVAL, min(MAX_INTERVAL, value))
        self.interval_var.set(format_interval(value))
        self._normalize_interval()

    def _update_buttons(self) -> None:
        self.play_button.configure(text="일시정지 (Space)" if self.playing else "시작 (Space)")
        self.random_button.configure(text="랜덤 ON (R)" if self.random_var.get() else "랜덤 OFF (R)")
        self.fullscreen_button.configure(text="GUI 화면 (Esc)" if self.fullscreen else "전체화면 (F/Esc)")

    def _update_status(self) -> None:
        if not self.files:
            folder_text = self._folder_status_text()
            self.status_var.set(f"{folder_text} | 이미지 0개")
            return
        index = self.current_file_index()
        position_text = f"{self.position + 1}/{len(self.files)}"
        mode = "랜덤" if self.random_var.get() else "순서"
        play = "재생 중" if self.playing else "대기"
        interval = format_interval(parse_interval_seconds(self.interval_var.get()))
        folder_text = self._folder_status_text()
        self.status_var.set(f"{play} | {mode} | {folder_text} | {position_text} | {interval}초 | {self.files[index].name}")

    def _folder_status_text(self) -> str:
        if not self.folders:
            return "선택된 폴더 없음"
        if len(self.folders) == 1:
            return str(self.folders[0])
        return f"폴더 {len(self.folders)}개"

    def close(self) -> None:
        self._cancel_timer()
        if self.hide_id:
            self.root.after_cancel(self.hide_id)
        if self.resize_id:
            self.root.after_cancel(self.resize_id)
        self.root.destroy()


def self_test() -> None:
    assert parse_interval_seconds("0") == MIN_INTERVAL
    assert parse_interval_seconds("2.5") == 2.5
    assert parse_interval_seconds("bad") == DEFAULT_INTERVAL
    assert parse_interval_seconds("99999") == MAX_INTERVAL
    assert format_interval(3.0) == "3"
    assert format_interval(2.5) == "2.5"
    assert build_order(4, False, 2) == ([0, 1, 2, 3], 2)
    if sys.platform.startswith("win"):
        assert format_tcl_path(Path("C:/tmp/tcl")) == "//?/C:/tmp/tcl"

    rng = random.Random(7)
    order, position = build_order(5, True, 3, rng)
    assert position == 0
    assert order[0] == 3
    assert sorted(order) == [0, 1, 2, 3, 4]

    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        Image.new("RGB", (24, 16), "#e44").save(folder / "b.JPG")
        Image.new("RGB", (16, 24), "#44e").save(folder / "a.png")
        (folder / "note.txt").write_text("ignore", encoding="utf-8")
        extra_folder = folder / "extra"
        extra_folder.mkdir()
        Image.new("RGB", (20, 20), "#4e4").save(extra_folder / "c.bmp")

        names = [p.name for p in list_images(folder)]
        assert names == ["a.png", "b.JPG"]
        all_names = [p.name for p in list_images_from_folders([extra_folder, folder])]
        assert all_names == ["c.bmp", "a.png", "b.JPG"]
        with Image.open(folder / "a.png") as image:
            assert image.size == (16, 24)

    print("self-test OK")


def smoke_test_gui() -> None:
    configure_tk_library_paths()
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        Image.new("RGB", (320, 180), "#f04").save(folder / "one.jpg")
        Image.new("RGB", (180, 320), "#04f").save(folder / "two.png")
        extra_folder = folder / "extra"
        extra_folder.mkdir()
        Image.new("RGB", (200, 200), "#0f4").save(extra_folder / "three.bmp")

        root = tk.Tk()
        app = GalleryApp(root)
        root.update_idletasks()
        root.update()

        app.load_folders([folder, extra_folder])
        assert len(app.folders) == 2
        assert len(app.files) == 3
        app.interval_var.set("1")
        app.toggle_random()
        assert app.random_var.get()
        app.next_image()
        app.toggle_slideshow()
        root.update_idletasks()
        root.update()
        assert app.playing
        assert app.fullscreen
        app.hide_controls()
        assert not app.controls_visible
        app.leave_fullscreen()
        app.stop_slideshow()
        app.close()
    print("gui smoke OK")


def main() -> None:
    configure_tk_library_paths()
    if "--self-test" in sys.argv:
        self_test()
        return
    if "--smoke-test-gui" in sys.argv:
        smoke_test_gui()
        return

    root = tk.Tk()
    app = GalleryApp(root)
    folders = [Path(arg) for arg in sys.argv[1:] if Path(arg).is_dir()][:MAX_FOLDERS]
    if folders:
        app.load_folders(folders)
    root.mainloop()


if __name__ == "__main__":
    main()
