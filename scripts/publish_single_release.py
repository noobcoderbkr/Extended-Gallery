"""Perform the explicitly approved, one-time ZIP-to-EXE Release replacement."""
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
REPOSITORY = 'noobcoderbkr/Extended-Gallery'
RELEASE_ID = 425373788
OLD_ASSET_ID = 681407759
OLD_DIGEST = 'sha256:1b32b2a049054eaad96a27007f138838510c8949fa21890bc0ed7452812e2626'
TAG = 'v0.1.0'


def gh(*args: str):
    return json.loads(subprocess.check_output(['gh', *args], text=True, encoding='utf-8'))


def main() -> None:
    executable = ROOT / 'dist_single/ExtendedGallery.exe'
    info = json.loads((ROOT / 'dist_single/validation.json').read_text(encoding='utf-8'))
    digest = hashlib.sha256(executable.read_bytes()).hexdigest()
    if info['single_exe'].get('status') != 'ok' or info['single_exe']['sha256'] != digest:
        raise RuntimeError('Standalone executable validation does not match')
    endpoint = f'repos/{REPOSITORY}/releases/{RELEASE_ID}'
    release = gh('api', endpoint)
    if release['tag_name'] != TAG or release['draft']:
        raise RuntimeError('The selected release changed')
    for asset in release['assets']:
        if asset['id'] == OLD_ASSET_ID:
            if asset.get('digest') != OLD_DIGEST:
                raise RuntimeError('The previous ZIP changed')
        elif asset['name'] != executable.name:
            raise RuntimeError('Unexpected attachment appeared; refusing to delete it')
    matching = [asset for asset in release['assets'] if asset['name'] == executable.name]
    if matching:
        if matching[0].get('digest') != f'sha256:{digest}':
            raise RuntimeError('An unrelated executable already exists')
    else:
        subprocess.run(['gh', 'release', 'upload', TAG, str(executable), '--repo', REPOSITORY], check=True)
    for attempt in range(5):
        release = gh('api', endpoint)
        asset = next(asset for asset in release['assets'] if asset['name'] == executable.name)
        if asset['state'] == 'uploaded' and asset.get('digest') == f'sha256:{digest}':
            break
        time.sleep(2)
    if asset['state'] != 'uploaded' or asset['size'] != executable.stat().st_size or asset.get('digest') != f'sha256:{digest}':
        raise RuntimeError('EXE verification failed; retaining the old ZIP')
    # Upload and checksum verification must succeed before any old asset is deleted.
    for old in release['assets']:
        if old['id'] == OLD_ASSET_ID:
            subprocess.run(['gh', 'api', '--method', 'DELETE', f'repos/{REPOSITORY}/releases/assets/{OLD_ASSET_ID}'], check=True)
    body = release.get('body') or ''
    body, ko_count = re.subn(r'### 실행 방법.*?### 단축키',
        '### 실행 방법\n1. `ExtendedGallery.exe`를 다운로드합니다.\n2. 다운로드한 파일을 실행합니다.\n\n'
        '압축 해제나 Python 설치가 필요 없습니다. 필요한 파일은 실행할 때 임시 폴더에 풀리며 '
        '앱 종료 후 정리됩니다. Windows 제목 표시줄에도 프로젝트 로고가 표시됩니다.\n\n### 단축키',
        body, flags=re.DOTALL)
    body, en_count = re.subn(r'### Getting Started.*?### Keyboard Shortcuts',
        '### Getting Started\n1. Download `ExtendedGallery.exe`.\n2. Run the downloaded file.\n\n'
        'No manual extraction or Python installation is required. Bundled files are extracted '
        'to a temporary directory and removed after the app exits. The Windows title bar uses '
        'the project logo.\n\n### Keyboard Shortcuts', body, flags=re.DOTALL)
    if ko_count != 1 or en_count != 1:
        raise RuntimeError('Release notes changed; manual instruction update is required')
    source = os.environ['GITHUB_SHA']
    body += f'\n\nBuild source: https://github.com/{REPOSITORY}/tree/{source}\n\nSHA-256: `{digest}`\n'
    notes = ROOT / 'dist_single/release-update.json'
    notes.write_text(json.dumps({'body': body}, ensure_ascii=False), encoding='utf-8')
    subprocess.run(['gh', 'api', '--method', 'PATCH', endpoint, '--input', str(notes), '--silent'], check=True)
    final = gh('api', endpoint)
    if len(final['assets']) != 1 or final['assets'][0]['name'] != executable.name:
        raise RuntimeError('Release attachments are not EXE-only')
    print('Published and verified:', final['html_url'])
    print('EXE:', final['assets'][0]['browser_download_url'])
    print('SHA-256:', digest)


if __name__ == '__main__':
    main()
