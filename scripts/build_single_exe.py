"""Package a tested Flutter distribution as one self-contained Windows EXE."""
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main() -> None:
    distribution = ROOT / 'dist_flutter/Extended-Gallery-Flutter-Windows-x64.zip'
    info = json.loads((ROOT / 'dist_flutter/validation.json').read_text(encoding='utf-8'))
    if info['bundled_gui_check'].get('window_icon') is not True:
        raise RuntimeError('Build and validate the corrected Windows app first')
    if info['bundled_gui_check'].get('startup_animation') is not True:
        raise RuntimeError('Build and validate the startup animation first')
    import importlib.metadata
    if importlib.metadata.version('PyInstaller') != '6.22.3':
        raise RuntimeError('Use the pinned PyInstaller 6.22.3')
    scratch = ROOT / 'build/single_exe'
    scratch.mkdir(parents=True, exist_ok=True)
    payload = scratch / 'gallery_payload.zip'
    shutil.copyfile(distribution, payload)
    output = ROOT / 'dist_single'
    subprocess.run([sys.executable, '-m', 'PyInstaller', '--noconfirm', '--clean',
        '--onefile', '--windowed', '--optimize', '2', '--name', 'ExtendedGallery',
        '--icon', str(ROOT / 'flutter_app/windows/runner/resources/app_icon.ico'),
        '--distpath', str(output), '--workpath', str(scratch / 'work'),
        '--specpath', str(scratch), '--add-data', 'gallery_payload.zip:.',
        '--exclude-module', 'tkinter', '--exclude-module', 'PIL',
        str(ROOT / 'scripts/single_exe_launcher.py')], check=True, cwd=ROOT)
    executable = output / 'ExtendedGallery.exe'
    # Exercise the one-file launcher itself with no Python on PATH.
    with tempfile.TemporaryDirectory(prefix='single-exe-check-') as temporary:
        checks = Path(temporary)
        photos = checks / '사진 폴더'
        photos.mkdir()
        from PIL import Image
        Image.new('RGB', (400, 200), '#487bb6').save(photos / '사진.tiff')
        env = dict(os.environ)
        windows = os.environ['SystemRoot']
        env['PATH'] = str(Path(windows) / 'System32') + os.pathsep + windows
        env['APPDATA'] = str(checks / 'appdata')
        for name in ('PYTHONHOME', 'PYTHONPATH', 'TCL_LIBRARY', 'TK_LIBRARY', 'GALLERY_TEST_WORKER'):
            env.pop(name, None)
        before = set(Path(tempfile.gettempdir()).glob('ExtendedGallery-*'))
        report = checks / 'result.json'
        subprocess.run([str(executable), '--smoke-test-gui', '--test-report', str(report), str(photos)],
            cwd=checks, env=env, check=True, timeout=120)
        result = json.loads(report.read_text(encoding='utf-8'))
        if result.get('status') != 'ok' or result.get('window_icon') is not True or result.get('startup_animation') is not True:
            raise RuntimeError('Single EXE application check failed')
        if set(Path(tempfile.gettempdir()).glob('ExtendedGallery-*')) != before:
            raise RuntimeError('Single EXE temporary application folder was not cleaned up')
    info['single_exe'] = {'status': 'ok', 'window_icon': True, 'temporary_cleanup': True,
        'startup_animation': True,
        'sha256': hashlib.sha256(executable.read_bytes()).hexdigest(), 'bytes': executable.stat().st_size}
    (output / 'validation.json').write_text(json.dumps(info, ensure_ascii=False, indent=2), encoding='utf-8')
    (output / 'SHA256SUMS.txt').write_text(info['single_exe']['sha256'] + '  ExtendedGallery.exe\n', encoding='utf-8')
    print('Built and verified single EXE:', executable)


if __name__ == '__main__':
    main()
