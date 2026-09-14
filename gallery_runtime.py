from __future__ import annotations

import os
import sys
from pathlib import Path


def format_tcl_path(path: Path) -> str:
    text = str(path).replace("\\", "/")
    if sys.platform.startswith("win") and len(text) >= 2 and text[1] == ":":
        return f"//?/{text}"
    return text


def configure_tk_library_paths() -> None:
    import tkinter

    meipass = getattr(sys, "_MEIPASS", None)
    if meipass:
        base = Path(meipass)
        folders = (("TCL_LIBRARY", "_tcl_data"), ("TK_LIBRARY", "_tk_data"))
    elif sys.platform.startswith("win"):
        base = Path(sys.base_prefix) / "tcl"
        folders = (
            ("TCL_LIBRARY", f"tcl{tkinter.TclVersion}"),
            ("TK_LIBRARY", f"tk{tkinter.TkVersion}"),
        )
    else:
        return
    for env_name, folder_name in folders:
        folder = base / folder_name
        if folder.is_dir() and (meipass or env_name not in os.environ):
            os.environ[env_name] = format_tcl_path(folder)
