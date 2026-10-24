from __future__ import annotations

import json
import os
import tempfile
from pathlib import Path


DEFAULT_LANGUAGE = "ko"
LANGUAGES = {"ko": "한국어", "en": "English"}

STRINGS = {
    "ko": {
        "open_folders": "폴더 열기 (최대 {max_folders}, O)",
        "previous": "이전 (←)",
        "start": "시작 (Space)",
        "pause": "일시정지 (Space)",
        "stop": "정지 (S)",
        "next": "다음 (→)",
        "random_on": "랜덤 ON (R)",
        "random_off": "랜덤 OFF (R)",
        "fullscreen": "전체화면 (F/Esc)",
        "exit_fullscreen": "GUI 화면 (Esc)",
        "seconds": "초:",
        "close": "닫기 (Q)",
        "choose_folders": "사진 폴더를 선택하세요\n최대 {max_folders}개",
        "initial_status": "폴더를 최대 {max_folders}개까지 선택하세요. 단축키: O",
        "no_images": "선택한 폴더에는 지원되는 이미지가 없습니다.",
        "loading": "이미지를 불러오는 중...",
        "unreadable_images": "읽을 수 있는 이미지가 없습니다.",
        "select_folder": "사진 폴더 선택 ({number}/{max_folders})",
        "duplicate_title": "중복 폴더",
        "duplicate_message": "이미 선택한 폴더입니다.",
        "add_folder_title": "폴더 추가",
        "add_folder_message": "다른 폴더도 추가할까요?\n({count}/{max_folders}개 선택됨)",
        "folder_error_title": "폴더 읽기 실패",
        "folder_error_message": "다음 폴더를 읽지 못했습니다.\n\n{details}",
        "no_images_title": "이미지 없음",
        "no_images_message": "선택한 폴더에서 지원되는 이미지 파일을 찾지 못했습니다.",
        "skipped_title": "이미지 건너뜀",
        "skipped_message": "읽을 수 없는 이미지 {count}개를 건너뛰었습니다.\n\n{details}",
        "more_errors": "외 {count}개",
        "status_empty": "{folders} | 이미지 0개",
        "status_unreadable": "{folders} | 읽을 수 있는 이미지 없음 | 건너뜀 {count}개",
        "status_main": "{playback} | {mode} | {folders} | {position} | {interval}초 | {filename}",
        "status_skipped": "{status} | 건너뜀 {count}개",
        "mode_random": "랜덤",
        "mode_sequential": "순서",
        "playing": "재생 중",
        "idle": "대기",
        "no_folders": "선택된 폴더 없음",
        "folder_count": "폴더 {count}개",
        "settings_error_title": "언어 설정 저장 실패",
        "settings_error_message": "언어를 전환했지만 다음 실행을 위한 설정을 저장하지 못했습니다.\n\n{details}",
    },
    "en": {
        "open_folders": "Open Folders (max {max_folders}, O)",
        "previous": "Previous (←)",
        "start": "Start (Space)",
        "pause": "Pause (Space)",
        "stop": "Stop (S)",
        "next": "Next (→)",
        "random_on": "Random ON (R)",
        "random_off": "Random OFF (R)",
        "fullscreen": "Fullscreen (F/Esc)",
        "exit_fullscreen": "Exit Fullscreen (Esc)",
        "seconds": "Seconds:",
        "close": "Close (Q)",
        "choose_folders": "Select photo folders\nUp to {max_folders} folders",
        "initial_status": "Select up to {max_folders} folders. Shortcut: O",
        "no_images": "The selected folders contain no supported images.",
        "loading": "Loading image...",
        "unreadable_images": "No readable images are available.",
        "select_folder": "Select Photo Folder ({number}/{max_folders})",
        "duplicate_title": "Duplicate Folder",
        "duplicate_message": "This folder has already been selected.",
        "add_folder_title": "Add Folder",
        "add_folder_message": "Would you like to add another folder?\n({count}/{max_folders} selected)",
        "folder_error_title": "Cannot Read Folders",
        "folder_error_message": "The following folders could not be read.\n\n{details}",
        "no_images_title": "No Images",
        "no_images_message": "No supported image files were found in the selected folders.",
        "skipped_title": "Images Skipped",
        "skipped_message": "Skipped {count} unreadable image(s).\n\n{details}",
        "more_errors": "...and {count} more",
        "status_empty": "{folders} | 0 images",
        "status_unreadable": "{folders} | No readable images | Skipped: {count}",
        "status_main": "{playback} | {mode} | {folders} | {position} | {interval}s | {filename}",
        "status_skipped": "{status} | Skipped: {count}",
        "mode_random": "Random",
        "mode_sequential": "Sequential",
        "playing": "Playing",
        "idle": "Idle",
        "no_folders": "No folders selected",
        "folder_count": "Folders: {count}",
        "settings_error_title": "Cannot Save Language",
        "settings_error_message": "The language was changed, but the preference could not be saved for the next launch.\n\n{details}",
    },
}


def translate(language: str, key: str, **values: object) -> str:
    return STRINGS[language][key].format(**values)


def settings_file() -> Path:
    appdata = os.environ.get("APPDATA")
    if appdata:
        return Path(appdata) / "ExtendedGallery" / "settings.json"
    config = Path(os.environ.get("XDG_CONFIG_HOME", str(Path.home() / ".config")))
    return config / "ExtendedGallery" / "settings.json"


def _read_settings(path: Path) -> dict:
    try:
        settings = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError, UnicodeError):
        return {}
    return settings if isinstance(settings, dict) else {}


def load_language(path: Path) -> str:
    language = _read_settings(path).get("language")
    return language if isinstance(language, str) and language in LANGUAGES else DEFAULT_LANGUAGE


def save_language(path: Path, language: str) -> None:
    if language not in LANGUAGES:
        raise ValueError(f"Unsupported language: {language}")
    settings = _read_settings(path)
    settings["language"] = language
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary_path = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as temporary:
            temporary_path = Path(temporary.name)
            json.dump(settings, temporary, ensure_ascii=False, indent=2)
        temporary_path.replace(path)
    finally:
        if temporary_path is not None:
            temporary_path.unlink(missing_ok=True)
