from __future__ import annotations

import argparse
import json
import random
import sys
import tkinter as tk
from collections.abc import Callable
from pathlib import Path
from tkinter import filedialog, messagebox

from PIL import Image, ImageOps, ImageTk

from gallery_core import (
    DEFAULT_INTERVAL, MAX_INTERVAL, MIN_INTERVAL,
    build_order, format_interval, list_images, list_images_from_folders,
    normalize_folder, normalize_folders, parse_interval_seconds,
)
from gallery_images import ImageProcessor
from gallery_i18n import LANGUAGES, load_language, save_language, settings_file, translate
from gallery_runtime import configure_tk_library_paths, format_tcl_path


APP_TITLE = "Extended Gallery"


class GalleryApp:
    def __init__(self, root: tk.Tk, settings_path: Path | None = None, *, background_loading: bool = True) -> None:
        self.root = root
        self.root.title(APP_TITLE)
        self.root.geometry("1100x760")
        self.root.minsize(720, 480)
        self.root.configure(bg="#0d0f14")
        self.settings_path = settings_path if settings_path is not None else settings_file()
        self.language_var = tk.StringVar(master=root, value=load_language(self.settings_path))
        self._placeholder_key = "choose_folders"

        self.folders: list[Path] = []
        self.files: list[Path] = []
        self.failed_files: set[Path] = set()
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
        self.background_loading = background_loading
        self.image_processor = ImageProcessor() if background_loading else None
        self._image_future = None
        self._image_poll_id: str | None = None
        self._image_path: Path | None = None
        self._requested_size: tuple[int, int] | None = None
        self._loaded_path: Path | None = None
        self._loaded_size: tuple[int, int] | None = None
        self._remaining_attempts = 0
        self._pending_direction = 1
        self._pending_errors: list[str] = []

        self.random_var = tk.BooleanVar(master=root, value=False)
        self.interval_var = tk.StringVar(master=root, value=format_interval(DEFAULT_INTERVAL))
        self.status_var = tk.StringVar(master=root)

        self._build_menu()
        self._build_ui()
        self._bind_keys()
        self._apply_language()

    def _text(self, key: str, **values: object) -> str:
        return translate(self.language_var.get(), key, **values)

    def _build_menu(self) -> None:
        self.menu_bar = tk.Menu(self.root)
        self.language_menu = tk.Menu(self.menu_bar, tearoff=False)
        for code, label in LANGUAGES.items():
            self.language_menu.add_radiobutton(
                label=label, value=code, variable=self.language_var,
                command=lambda language=code: self.set_language(language),
            )
        self.menu_bar.add_cascade(label="Language", menu=self.language_menu, underline=0)
        self.root.configure(menu=self.menu_bar)

    def set_language(self, language: str) -> None:
        if language not in LANGUAGES:
            raise ValueError(f"Unsupported language: {language}")
        self.language_var.set(language)
        self._apply_language()
        try:
            save_language(self.settings_path, language)
        except OSError as exc:
            messagebox.showwarning(
                self._text("settings_error_title"),
                self._text("settings_error_message", details=str(exc)), parent=self.root,
            )

    def _apply_language(self) -> None:
        for widget, key in (
            (self.open_button, "open_folders"), (self.prev_button, "previous"),
            (self.stop_button, "stop"), (self.next_button, "next"),
            (self.interval_label, "seconds"), (self.quit_button, "close"),
        ):
            widget.configure(text=self._text(key))
        if self.original_image is None:
            self.image_label.configure(text=self._text(self._placeholder_key))
        self._update_buttons()
        self._update_status()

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

        self.open_button = tk.Button(self.toolbar, command=self.open_folder, **button_style)
        self.prev_button = tk.Button(self.toolbar, command=self.previous_image, **button_style)
        self.play_button = tk.Button(self.toolbar, command=self.toggle_slideshow, **button_style)
        self.stop_button = tk.Button(self.toolbar, command=self.stop_slideshow, **button_style)
        self.next_button = tk.Button(self.toolbar, command=self.next_image, **button_style)
        self.random_button = tk.Checkbutton(
            self.toolbar,
            variable=self.random_var,
            command=self.on_random_changed,
            **toggle_style,
        )
        self.fullscreen_button = tk.Button(
            self.toolbar,
            command=self.toggle_fullscreen,
            **button_style,
        )

        self.interval_label = tk.Label(
            self.toolbar,
            bg="#111722",
            fg="#b7c1d2",
            font=("Malgun Gothic", 10),
        )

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
        self.interval_box.bind("<Return>", self._commit_interval)
        self.interval_box.bind("<FocusOut>", lambda _event: self._normalize_interval())

        self.quit_button = tk.Button(self.toolbar, command=self.close, **button_style)
        self.toolbar_widgets = (
            self.open_button, self.prev_button, self.play_button, self.stop_button,
            self.next_button, self.random_button, self.fullscreen_button,
            self.interval_label, self.minus_button, self.interval_box,
            self.plus_button, self.quit_button,
        )
        self.toolbar.bind("<Configure>", self._layout_toolbar)

        self.image_label = tk.Label(
            self.root,
            bg="#080a0f",
            fg="#d9e2f1",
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
        self.status_bar.pack(side=tk.BOTTOM, fill=tk.X, before=self.image_label)

    def _layout_toolbar(self, _event: tk.Event | None = None) -> None:
        width = self.toolbar.winfo_width()
        if width <= 1:
            return
        padding, gap = 8, 6
        x = y = padding
        row_height = 0
        for widget in self.toolbar_widgets:
            item_width = min(widget.winfo_reqwidth(), max(1, width - 2 * padding))
            item_height = widget.winfo_reqheight()
            if x > padding and x + item_width > width - padding:
                x = padding
                y += row_height + gap
                row_height = 0
            widget.place(x=x, y=y, width=item_width, height=item_height)
            x += item_width + gap
            row_height = max(row_height, item_height)
        self.toolbar.configure(height=y + row_height + padding)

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
            "<Escape>": self.leave_fullscreen,
            "<plus>": lambda: self.adjust_interval(1),
            "<KP_Add>": lambda: self.adjust_interval(1),
            "<minus>": lambda: self.adjust_interval(-1),
            "<KP_Subtract>": lambda: self.adjust_interval(-1),
            "<q>": self.close,
            "<Q>": self.close,
        }
        for key, action in bindings.items():
            self.root.bind(key, lambda event, fn=action: self._handle_shortcut(event, fn))
        self.root.bind("<Motion>", lambda _event: self.on_mouse_motion())
        self.root.protocol("WM_DELETE_WINDOW", self.close)

    def _handle_shortcut(self, event: tk.Event, action: Callable[[], object]) -> str | None:
        widget_class = event.widget.winfo_class()
        if widget_class in {"Entry", "TEntry", "Spinbox", "TSpinbox", "Text", "TCombobox"}:
            if event.keysym != "Escape":
                return None
        if event.keysym == "space" and widget_class in {
            "Button", "TButton", "Checkbutton", "TCheckbutton", "Radiobutton", "TRadiobutton",
        }:
            return None
        action()
        return "break"

    def _commit_interval(self, _event: tk.Event) -> str:
        self._normalize_interval()
        self.root.focus_set()
        return "break"

    def open_folder(self) -> None:
        self.pause_slideshow()
        selected_folders: list[Path] = []
        selected_keys: set[Path] = set()
        initial_dir = str(self.folders[-1]) if self.folders else None

        while True:
            dialog_options = {
                "title": self._text("select_folder", number=len(selected_folders) + 1),
                "parent": self.root,
            }
            if initial_dir:
                dialog_options["initialdir"] = initial_dir

            selected = filedialog.askdirectory(**dialog_options)
            if not selected:
                break

            folder = normalize_folder(Path(selected))
            if folder in selected_keys:
                messagebox.showinfo(self._text("duplicate_title"), self._text("duplicate_message"), parent=self.root)
                initial_dir = str(folder)
                continue

            selected_folders.append(folder)
            selected_keys.add(folder)
            initial_dir = str(folder)

            if not messagebox.askyesno(
                self._text("add_folder_title"),
                self._text("add_folder_message", count=len(selected_folders)), parent=self.root,
            ):
                break

        if selected_folders:
            self.load_folders(selected_folders)

    def load_folder(self, folder: Path) -> None:
        self.load_folders([folder])

    def load_folders(self, folders: list[Path]) -> None:
        self.stop_slideshow(leave_fullscreen=False)
        self._cancel_image_load()
        readable_folders: list[Path] = []
        files: list[Path] = []
        errors: list[str] = []
        for folder in normalize_folders(folders):
            try:
                folder_files = list_images(folder)
            except OSError as exc:
                errors.append(f"{folder}\n{exc}")
            else:
                readable_folders.append(folder)
                files.extend(folder_files)
        if errors:
            messagebox.showwarning(
                self._text("folder_error_title"),
                self._text("folder_error_message", details="\n\n".join(errors)), parent=self.root,
            )
        if not readable_folders:
            return
        self.folders = readable_folders
        self.files = files
        self.failed_files.clear()
        self._loaded_path = None
        self._loaded_size = None
        if self.background_loading:
            self.original_image = None
            self.photo = None
            self.image_label.configure(image="", text=self._text("loading"))
        current_index = 0 if files else -1
        self.order, self.position = build_order(len(files), self.random_var.get(), current_index)
        if files:
            self.show_current()
        else:
            self.original_image = None
            self.photo = None
            self._placeholder_key = "no_images"
            self.image_label.configure(image="", text=self._text(self._placeholder_key))
            messagebox.showinfo(self._text("no_images_title"), self._text("no_images_message"), parent=self.root)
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

    def show_current(self, direction: int = 1) -> None:
        if self.background_loading:
            self._show_current_background(direction)
            return
        errors: list[str] = []
        # Limit retries to one pass, including when every image is unreadable.
        for _ in range(len(self.order)):
            path = self.current_path()
            if path is None:
                return
            if path not in self.failed_files:
                try:
                    with Image.open(path) as image:
                        self.original_image = ImageOps.exif_transpose(image).copy()
                except (OSError, ValueError, SyntaxError, Image.DecompressionBombError) as exc:
                    self.failed_files.add(path)
                    errors.append(f"{path.name}: {exc}")
                else:
                    try:
                        self.render_current()
                    except (OSError, ValueError, RuntimeError, MemoryError, tk.TclError) as exc:
                        self.failed_files.add(path)
                        errors.append(f"{path.name} (render): {exc}")
                    else:
                        break
            self.position = (self.position + direction) % len(self.order)
        else:
            self.original_image = None
            self.photo = None
            self._placeholder_key = "unreadable_images"
            self.image_label.configure(image="", text=self._text(self._placeholder_key))
            self.playing = False
            self._cancel_timer()
        self._update_status()
        self._update_buttons()
        self._notify_skipped(errors)

    def _notify_skipped(self, errors: list[str]) -> None:
        # Modal warnings must never interrupt an unattended slideshow.
        if not errors or self.playing:
            return
        details = "\n".join(errors[:5])
        if len(errors) > 5:
            details += "\n" + self._text("more_errors", count=len(errors) - 5)
        messagebox.showwarning(
            self._text("skipped_title"),
            self._text("skipped_message", count=len(errors), details=details),
            parent=self.root,
        )

    def _viewport_size(self) -> tuple[int, int]:
        return max(1, self.image_label.winfo_width()), max(1, self.image_label.winfo_height())

    def _cancel_image_load(self) -> None:
        if self._image_poll_id is not None:
            self.root.after_cancel(self._image_poll_id)
            self._image_poll_id = None
        if self._image_future is not None:
            self._image_future.cancel()
            self._image_future = None
        self._image_path = None
        self._requested_size = None

    def _show_current_background(self, direction: int = 1) -> None:
        self._cancel_image_load()
        self._remaining_attempts = len(self.order)
        self._pending_direction = direction
        self._pending_errors = []
        if self.current_path() != self._loaded_path:
            self.original_image = None
            self.photo = None
            self.image_label.configure(image="", text=self._text("loading"))
        self._request_background_image()

    def _request_background_image(self) -> None:
        while self._remaining_attempts > 0:
            path = self.current_path()
            if path is None:
                break
            if path not in self.failed_files:
                self._image_path = path
                self._requested_size = self._viewport_size()
                self._image_future = self.image_processor.submit(path, self._requested_size)
                self._image_poll_id = self.root.after(25, self._poll_background_image)
                return
            self.position = (self.position + self._pending_direction) % len(self.order)
            self._remaining_attempts -= 1
        self.original_image = None
        self.photo = None
        self._loaded_path = None
        self._loaded_size = None
        self.image_label.configure(image="", text=self._text("unreadable_images"))
        self.playing = False
        self._cancel_timer()
        self._update_status()
        self._update_buttons()
        self._notify_skipped(self._pending_errors)

    def _fail_background_image(self, stage: str, exc: Exception) -> None:
        path = self._image_path
        if path is not None:
            self.failed_files.add(path)
            self._pending_errors.append(f"{path.name} ({stage}): {exc}")
        self._image_future = None
        self._image_path = None
        self._requested_size = None
        self.position = (self.position + self._pending_direction) % len(self.order)
        self._remaining_attempts -= 1
        self._request_background_image()

    def _poll_background_image(self) -> None:
        self._image_poll_id = None
        future = self._image_future
        if future is None:
            return
        if not future.done():
            self._image_poll_id = self.root.after(25, self._poll_background_image)
            return
        try:
            image = future.result()
        except Exception as exc:
            self._fail_background_image("decode", exc)
            return

        path = self._image_path
        size = self._requested_size
        try:
            photo = ImageTk.PhotoImage(image)
            self.image_label.configure(image=photo, text="")
        except Exception as exc:
            self._fail_background_image("render", exc)
            return

        self.original_image = image
        self.photo = photo
        self._loaded_path = path
        self._loaded_size = size
        self._image_future = None
        self._image_path = None
        self._requested_size = None
        self._update_status()
        self._update_buttons()
        self._notify_skipped(self._pending_errors)
        if self.playing:
            # Count the slideshow interval from when the photo becomes visible.
            self._schedule_next()

    def queue_render(self) -> None:
        if self.resize_id:
            self.root.after_cancel(self.resize_id)
        self.resize_id = self.root.after(60, self._render_on_resize)

    def _render_on_resize(self) -> None:
        try:
            self.render_current()
        except (OSError, ValueError, RuntimeError, MemoryError, tk.TclError) as exc:
            path = self.current_path()
            if path is not None:
                self.failed_files.add(path)
            self.show_current()
            self._notify_skipped([f"{path.name} (render): {exc}"] if path else [])

    def render_current(self) -> None:
        self.resize_id = None
        if self.background_loading:
            path = self.current_path()
            size = self._viewport_size()
            if path is not None and (
                (self._loaded_path != path or self._loaded_size != size)
                and (self._image_path != path or self._requested_size != size)
            ):
                self.show_current()
            return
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
        if len(self.failed_files) == len(self.files):
            return
        self.playing = True
        self.enter_fullscreen()
        if not self.background_loading or self._image_future is None:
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
        self._cancel_timer()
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
        self.show_current(direction)
        if self.playing and (not self.background_loading or self._image_future is None):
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
        self.status_bar.pack(side=tk.BOTTOM, fill=tk.X, before=self.image_label)
        self.controls_visible = True

    def hide_controls(self) -> None:
        if self.hide_id:
            self.root.after_cancel(self.hide_id)
            self.hide_id = None
        if not self.fullscreen:
            return
        if self.root.focus_get() == self.interval_box:
            self._schedule_hide_controls()
            return
        self.toolbar.pack_forget()
        self.status_bar.pack_forget()
        self.controls_visible = False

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
        self.play_button.configure(text=self._text("pause" if self.playing else "start"))
        self.random_button.configure(text=self._text("random_on" if self.random_var.get() else "random_off"))
        self.fullscreen_button.configure(text=self._text("exit_fullscreen" if self.fullscreen else "fullscreen"))
        readable = len(self.files) > len(self.failed_files)
        self.prev_button.configure(state=tk.NORMAL if readable else tk.DISABLED)
        self.next_button.configure(state=tk.NORMAL if readable else tk.DISABLED)
        self.play_button.configure(state=tk.NORMAL if readable or not self.files else tk.DISABLED)
        self._layout_toolbar()

    def _update_status(self) -> None:
        if not self.files:
            folder_text = self._folder_status_text()
            self.status_var.set(
                self._text("status_empty", folders=folder_text) if self.folders else self._text("initial_status")
            )
            return
        if len(self.failed_files) == len(self.files):
            self.status_var.set(self._text("status_unreadable", folders=self._folder_status_text(), count=len(self.failed_files)))
            return
        index = self.current_file_index()
        position_text = f"{self.position + 1}/{len(self.files)}"
        mode = self._text("mode_random" if self.random_var.get() else "mode_sequential")
        play = self._text("playing" if self.playing else "idle")
        interval = format_interval(parse_interval_seconds(self.interval_var.get()))
        folder_text = self._folder_status_text()
        self.status_var.set(self._text(
            "status_main", playback=play, mode=mode, folders=folder_text,
            position=position_text, interval=interval, filename=self.files[index].name,
        ))
        if self.failed_files:
            self.status_var.set(self._text("status_skipped", status=self.status_var.get(), count=len(self.failed_files)))

    def _folder_status_text(self) -> str:
        if not self.folders:
            return self._text("no_folders")
        if len(self.folders) == 1:
            return str(self.folders[0])
        return self._text("folder_count", count=len(self.folders))

    def close(self) -> None:
        self._cancel_timer()
        if self.hide_id:
            self.root.after_cancel(self.hide_id)
        if self.resize_id:
            self.root.after_cancel(self.resize_id)
        self._cancel_image_load()
        if self.image_processor is not None:
            self.image_processor.close()
        self.root.destroy()


def self_test() -> None:
    from gallery_checks import run_self_test

    run_self_test(sys.modules[__name__])


def smoke_test_gui() -> None:
    from gallery_checks import run_gui_smoke_test

    run_gui_smoke_test(sys.modules[__name__])


def main() -> int:
    parser = argparse.ArgumentParser(description="View photos from multiple folders.")
    checks = parser.add_mutually_exclusive_group()
    checks.add_argument("--self-test", action="store_true")
    checks.add_argument("--smoke-test-gui", action="store_true")
    parser.add_argument("--test-report", type=Path, help="Write diagnostic results as JSON.")
    parser.add_argument("folders", nargs="*", type=Path)
    args = parser.parse_args()
    if args.test_report and not (args.self_test or args.smoke_test_gui):
        parser.error("--test-report requires a diagnostic option")
    configure_tk_library_paths()
    if args.self_test or args.smoke_test_gui:
        result = {"check": "self-test" if args.self_test else "smoke-test-gui", "status": "ok"}
        try:
            (self_test if args.self_test else smoke_test_gui)()
        except Exception as exc:
            result.update(status="error", error=f"{type(exc).__name__}: {exc}")
            if sys.stderr is not None:
                print(result["error"], file=sys.stderr)
        if args.test_report:
            args.test_report.write_text(json.dumps(result, ensure_ascii=False), encoding="utf-8")
        return 0 if result["status"] == "ok" else 1

    root = tk.Tk()
    app = GalleryApp(root)
    if args.folders:
        app.load_folders(args.folders)
    root.mainloop()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
