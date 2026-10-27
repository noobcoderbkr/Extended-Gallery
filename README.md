# Extended Gallery

<img src="https://raw.githubusercontent.com/noobcoderbkr/Extended-Gallery/30a48911b178099e452bf700dd00bad610607cd6/flutter_app/assets/brand/logo.png" width="64" height="64" alt="Extended Gallery 로고">

**한국어** | [English](README.en.md)

여러 폴더에 나뉜 사진을 하나의 슬라이드쇼로 감상하는 Windows용 사진 뷰어입니다.

**[Windows EXE 다운로드](https://github.com/noobcoderbkr/Extended-Gallery/releases/latest/download/ExtendedGallery.exe)** · [Release 안내](https://github.com/noobcoderbkr/Extended-Gallery/releases/latest)

## 다운로드 및 실행

1. 위 링크에서 `ExtendedGallery.exe`를 다운로드합니다.
2. 다운로드한 EXE를 실행합니다.

Windows x64용입니다. Python 설치나 ZIP 압축 해제, 별도 `backend`·`data` 폴더가 필요하지 않습니다. 필요한 구성 요소는 실행할 때 임시 폴더에 풀리고 앱 종료 후 정리됩니다. 실행 파일에는 디지털 서명이 없습니다.

## 주요 기능

- 서로 다른 위치의 사진 폴더를 개수 제한 없이 함께 열기
- JPG/JPEG, PNG, BMP, GIF, WEBP, TIF/TIFF 지원
- 이전·다음 사진 이동, 자동 슬라이드쇼, 일시정지, 무작위 순서
- 1~3,600초 범위의 사진 표시 간격 설정 및 화살표로 1초씩 조절
- 전체화면과 자동으로 숨겨지는 조작부
- 한국어·영어 전환 및 선택 언어 저장
- JPEG EXIF 방향 보정, TIFF 첫 페이지 표시, 읽을 수 없는 이미지 건너뛰기

원본 사진을 이동하거나 수정하지 않습니다. 하위 폴더는 자동 탐색하지 않으며, GIF와 여러 페이지 TIFF는 첫 프레임·첫 페이지만 표시합니다.

## 사용 방법

1. **폴더 열기**를 누르거나 `O` 키를 누릅니다.
2. 사진 폴더를 선택합니다. 다른 위치의 폴더도 열려면 **폴더 추가**를 선택합니다.
3. **n개 폴더 열기**를 누르면 기존 폴더와 새로 지정한 폴더를 합쳐 엽니다.
   **각 폴더 옆 × 버튼**으로 목록에서 제거할 수 있습니다. 실제 폴더는 삭제되지 않으며, **취소**하면 기존 목록이 유지됩니다.
   **취소**하면 재생 상태도 유지합니다.
4. 재생 버튼이나 `Space`로 슬라이드쇼를 시작합니다. 시작하면 전체화면으로 전환됩니다.

사진은 폴더 선택 순서대로 합치며, 각 폴더 안에서는 파일명 순으로 표시합니다. 전체화면에서 마우스를 움직이거나 `Tab`을 누르면 숨겨진 조작부가 다시 나타납니다.

폴더 선택창에서 방금 지정한 항목을 먼저 보여줍니다. 폴더 개수에는 제한이 없으며, 각 폴더 옆 빨간 × 버튼으로 목록에서 제거할 수 있습니다.

### 언어와 라이선스 메뉴

오른쪽 위 **더 보기(⋯)**에서 `한국어` 또는 `English`를 선택합니다. 보고 있는 사진과 재생 상태를 유지하면서 언어가 바뀝니다. 선택한 언어는 `%APPDATA%\ExtendedGallery\settings.json`에 저장됩니다.

같은 메뉴의 **앱 정보 및 라이선스**에서 프로젝트 라이선스와 제3자 고지를 확인할 수 있습니다. Windows 폴더 선택창의 일부 문구는 운영체제 표시 언어를 따릅니다.

### 단축키

| 기능 | 키 |
| --- | --- |
| 폴더 열기 | `O` |
| 재생 / 일시정지 | `Space` |
| 재생 정지 | `S` |
| 이전 / 다음 사진 | `←` / `→` |
| 무작위 순서 전환 | `R` |
| 전체화면 전환 | `F` |
| 전체화면 해제 | `Esc` |
| 표시 간격 늘리기 / 줄이기 | `+` / `-` |
| 숨겨진 전체화면 조작부 표시 | `Tab` |
| 종료 | `Q` |

간격 입력란에 커서가 있을 때는 방향키와 문자 키로 입력값을 편집합니다. `Enter`를 누르면 적용됩니다.

## 소스와 개발자용 빌드

배포 앱은 Flutter/Dart 화면과 로컬 Python/Pillow 이미지 엔진으로 구성됩니다. 현재 배포 앱의 소스는 **[feature/flutter-python-desktop 브랜치](https://github.com/noobcoderbkr/Extended-Gallery/tree/feature/flutter-python-desktop)**에 있습니다. `main`의 `gallery_app.py`는 기존 Tkinter 버전입니다.

Windows x64, Flutter **3.47.8**, CPython **3.13 x64**, Visual Studio의 **Desktop development with C++** 도구가 필요합니다. Flutter 명령을 사용할 수 있는 개발 환경에서 실행하세요.

```powershell
git clone --branch feature/flutter-python-desktop --single-branch https://github.com/noobcoderbkr/Extended-Gallery.git
cd Extended-Gallery
python -m venv .venv
.\.venv\Scripts\python.exe scripts\build_flutter.py
.\.venv\Scripts\python.exe scripts\build_single_exe.py
```

최종 단일 파일은 `dist_single/ExtendedGallery.exe`입니다. `dist_flutter/`의 ZIP은 단일 EXE를 만드는 중간 배포 묶음입니다. 첫 번째 빌드 스크립트는 Python 회귀 테스트, Flutter 정적 분석·테스트와 실제 앱 진단을 실행합니다. 두 번째 스크립트는 단독 실행과 임시 파일 정리를 검사합니다.

- [Flutter/Python 구조와 개발 안내](https://github.com/noobcoderbkr/Extended-Gallery/blob/feature/flutter-python-desktop/docs/FLUTTER_PYTHON.md)
- [디자인과 로고 원본](https://github.com/noobcoderbkr/Extended-Gallery/blob/feature/flutter-python-desktop/docs/DESIGN.md)

<details>
<summary>기존 Python/Tkinter 버전 실행 및 빌드</summary>

Python 3.10 이상과 Tkinter가 필요합니다. 해당 소스 폴더에서 실행합니다.

```powershell
python -m pip install -r requirements.txt
python gallery_app.py
```

기존 버전의 Windows EXE 빌드:

```powershell
python scripts/build_exe.py
```

기존 버전의 결과물은 `dist/GallerySlideshow.exe`이며, Flutter 단일 EXE인 `ExtendedGallery.exe`와 구분됩니다. 기존 버전에서는 상단 `Language` 메뉴로 언어를 바꿉니다.

</details>

## 라이선스

Copyright © 2026 noobcoderbkr.

[Extended-Gallery Non-Commercial, No-Redistribution License](LICENSE)가 적용됩니다.

- 비상업적 사용과 개인적인 수정을 허용합니다.
- 상업적 사용에는 저작권자의 사전 서면 허가가 필요합니다.
- 원본·수정본 모두 소스와 실행 파일의 전체 또는 일부를 재배포하려면 사전 서면 허가가 필요합니다.
- 원저작자의 저작권 표시와 라이선스 내용을 유지해야 합니다.

GitHub 약관에 따른 열람·fork 권한과 관련 법률상 제한할 수 없는 권리는 유지됩니다. 제3자 구성 요소에는 각각의 라이선스가 적용됩니다. 정확한 조건은 [LICENSE](LICENSE)를 확인하세요.
