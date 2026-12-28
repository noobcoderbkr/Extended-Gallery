"""Launch the bundled Flutter application from a disposable private directory."""
from __future__ import annotations

import ctypes
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile


def main() -> int:
    payload = Path(__file__).resolve().with_name('gallery_payload.zip')
    # The archive is a build-time asset, never a downloaded/user-supplied payload.
    with tempfile.TemporaryDirectory(prefix='ExtendedGallery-') as temporary:
        target = Path(temporary).resolve()
        with zipfile.ZipFile(payload) as archive:
            for item in archive.infolist():
                destination = (target / item.filename).resolve()
                if not destination.is_relative_to(target):
                    raise ValueError('Invalid bundled application path')
            archive.extractall(target)
        application = target / 'Extended-Gallery-Flutter-Windows-x64/ExtendedGallery.exe'
        if not application.is_file():
            raise FileNotFoundError('Bundled application is missing')
        env = dict(os.environ)
        env['PYINSTALLER_RESET_ENVIRONMENT'] = '1'
        # Do not pass the launcher's bundled DLL search directory to Flutter.
        ctypes.windll.kernel32.SetDllDirectoryW(None)
        # Preserve the caller's working directory, including relative photo paths.
        return subprocess.run([str(application), *sys.argv[1:]], env=env).returncode


if __name__ == '__main__':
    try:
        raise SystemExit(main())
    except Exception:
        ctypes.windll.user32.MessageBoxW(None,
            'Extended Gallery could not start. Check available temporary disk space and download the file again.\n\n'
            'Extended Gallery를 시작할 수 없습니다. 임시 디스크 공간과 다운로드 파일을 확인해 주세요.',
            'Extended Gallery', 0x10)
        raise SystemExit(1)
