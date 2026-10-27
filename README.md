# Extended Gallery

<img src="flutter_app/assets/brand/logo.png" width="64" height="64" alt="Extended Gallery logo">

**한국어** | [English](README.en.md)

Flutter 메인 화면과 Python/Pillow 이미지 엔진으로 구성한 사진 갤러리/슬라이드쇼 프로그램입니다. 사진 폴더를 최대 5개까지 선택해 함께 감상할 수 있으며, 기존 Tkinter 버전도 유지합니다.

## Flutter + Python 버전 (Windows)

2.1 버전은 사진 중심의 밝은 도구 막대와 단색 프레임 로고를 적용했습니다.
전체화면의 조작부는 사진 위에 표시되며 자동으로 숨겨져도 사진 크기는 유지됩니다.
[디자인과 로고 원본](docs/DESIGN.md)을 확인할 수 있습니다.

Flutter가 화면과 슬라이드쇼를 담당하고, 앱에 함께 포함된 Python 엔진이 기존
Pillow 이미지 처리 코드를 실행하는 버전을 추가했습니다. Python 별도 설치 없이
배포 ZIP 전체를 압축 해제한 뒤 `ExtendedGallery.exe`를 실행할 수 있습니다.

개발·빌드에는 Flutter 3.47.8, Python 3.13 x64, Visual Studio C++ 도구가 필요합니다.

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe scripts\build_flutter.py
```

결과물은 `dist_flutter/Extended-Gallery-Flutter-Windows-x64.zip`입니다.
기존 Tkinter 버전도 아래 안내대로 사용할 수 있습니다.
[구조·개발·Python 연산 추가 방법](docs/FLUTTER_PYTHON.md)을 참고하세요.

## 기존 Python 버전의 개발 목적

이 프로그램은 여러 위치에 나뉘어 저장된 사진을 복잡한 사진 관리 프로그램 없이 빠르게 감상하기 위해 만들었습니다. 일반 이미지 뷰어는 보통 한 폴더를 기준으로 사진을 보여주기 때문에, 날짜별·행사별·작업별로 폴더가 나뉘어 있으면 폴더를 계속 바꿔 열어야 합니다. Extended Gallery는 최대 5개의 폴더를 선택해 여러 폴더의 이미지를 하나의 목록처럼 이어서 볼 수 있도록 하는 데 목적이 있습니다.

특히 다음과 같은 상황을 염두에 두었습니다.

- 여행, 행사, 촬영 작업처럼 사진이 여러 폴더에 나뉘어 저장되어 있을 때
- 사진을 정리하거나 선별하기 전에 전체 이미지를 빠르게 훑어보고 싶을 때
- 발표, 전시, 감상용 화면처럼 자동 슬라이드쇼가 필요할 때
- 무거운 사진 관리 앱 대신 실행 파일 하나로 간단히 사진을 보고 싶을 때

그래서 이 프로그램은 사진 데이터베이스를 만들거나 원본 파일을 이동·수정하지 않고, 선택한 폴더 안의 이미지 파일을 읽어 화면에 표시하는 데 집중합니다. 사용자가 먼저 많은 사진을 편하게 보고, 넘기고, 랜덤으로 섞어 보면서 필요한 이미지를 파악할 수 있도록 가볍고 단순한 도구로 설계했습니다.

## 주요 기능

- 사진 폴더 최대 5개 선택
- JPG, PNG, BMP, GIF, WEBP, TIFF 이미지 지원
- 이전/다음 이미지 이동
- 슬라이드쇼 시작, 일시정지, 정지
- 초 단위 넘김 간격 설정
- 순서 보기와 랜덤 보기 전환
- 슬라이드쇼 시작 시 자동 전체화면 전환
- 전체화면에서 버튼과 상태바 자동 숨김
- Windows용 단일 실행 파일 빌드 지원
- 손상된 이미지 건너뛰기와 폴더 접근 오류 안내
- 창 너비에 맞춰 줄바꿈되는 도구 모음
- 상단 Language 메뉴에서 한국어/영어 전환 및 선택 언어 저장

## 폴더 구조

```text
.
├── .github/
│   └── workflows/
│       └── ci.yml
├── scripts/
│   ├── build_exe.bat
│   ├── build_exe.ps1
│   ├── build_exe.py
│   └── run_app.bat
├── tests/
│   ├── test_gallery.py
│   └── test_language.py
├── .gitattributes
├── .gitignore
├── flutter_app/
├── python_worker/
├── docs/FLUTTER_PYTHON.md
├── gallery_app.py
├── gallery_checks.py
├── gallery_i18n.py
├── gallery_runtime.py
├── GITHUB_UPLOAD_COMMANDS.md
├── LICENSE
├── README.md
├── README.en.md
├── requirements-build.txt
└── requirements.txt
```

## 실행 방법 (기존 Python 버전)

Python 3.10 이상이 필요합니다.

```powershell
python -m pip install -r requirements.txt
python gallery_app.py
```

Windows에서 배치 파일로 실행할 수도 있습니다.

```bat
scripts\run_app.bat
```

Python 실행 파일 경로를 직접 지정해야 하는 환경이면 `PYTHON_EXE`를 설정하세요.

```bat
set PYTHON_EXE=C:\Path\To\python.exe
scripts\run_app.bat
```

## 언어 전환

창 상단의 `Language` 메뉴에서 `한국어` 또는 `English`를 선택하세요. 버튼, 상태 표시, 빈 화면 안내, 앱이 표시하는 대화상자의 제목과 메시지가 즉시 바뀝니다. 보고 있는 사진, 재생 순서, 재생 간격과 재생 상태는 유지됩니다.

기본 언어는 한국어이며, 선택한 언어는 Windows의 `%APPDATA%\ExtendedGallery\settings.json`에 저장되어 다음 실행에도 적용됩니다. 폴더 선택창 등 운영체제가 제공하는 버튼과 오류 세부 내용은 Windows 표시 언어를 따를 수 있습니다.

## 사용 방법

1. `폴더 열기` 버튼을 누르거나 `O` 키를 누릅니다.
2. 첫 번째 사진 폴더를 선택합니다.
3. 다른 폴더도 추가할지 묻는 창에서 `예`를 누르면 폴더를 더 선택할 수 있습니다.
4. 최대 5개 폴더까지 선택하면 프로그램이 선택한 폴더들의 이미지를 합쳐서 보여줍니다.

명령줄에서도 여러 폴더를 지정할 수 있습니다. 같은 폴더는 한 번만 포함하며, 처음 등장한 서로 다른 폴더를 최대 5개까지 사용합니다.

```powershell
python gallery_app.py "C:\Photos\Travel" "D:\Photos\Family"
```

폴더 선택 순서대로 이미지를 합치고, 각 폴더 안에서는 파일명 순으로 정렬합니다. 하위 폴더는 자동 탐색하지 않습니다. GIF와 여러 페이지 TIFF는 첫 프레임만 표시합니다.

읽을 수 없는 폴더는 안내 후 건너뜁니다. 모든 폴더를 읽지 못하면 기존 사진 목록을 유지합니다. 손상된 이미지는 해당 목록에서 건너뛰며, 읽을 수 있는 사진이 하나도 없으면 재생을 중단합니다. 파일을 복구한 후 폴더를 다시 열면 재시도합니다.

## 단축키

| 기능 | 키 |
| --- | --- |
| 폴더 열기 | `O` |
| 시작 / 일시정지 | `Space` |
| 정지 | `S` |
| 이전 / 다음 | `Left`, `Right` |
| 랜덤 토글 | `R` |
| 전체화면 전환 / 해제 | `F` / `Esc` |
| 넘김 시간 조절 | `+`, `-` |
| 닫기 | `Q` |

시간 입력란에 커서가 있을 때는 방향키와 문자 키를 입력 편집에 사용합니다. Enter로 입력값을 적용할 수 있습니다.

## EXE 빌드 (기존 Python 버전)

PowerShell:

```powershell
.\scripts\build_exe.ps1
```

CMD:

```bat
scripts\build_exe.bat
```

두 명령은 공통 빌드 스크립트 `scripts/build_exe.py`를 실행합니다. 이 스크립트는 `requirements-build.txt`의 빌드 의존성을 설치하고, GUI 환경을 확인한 다음 EXE를 생성합니다. 완성된 EXE에서도 자체 테스트와 GUI 테스트를 실행하며, 어느 단계든 실패하면 실패 코드로 종료합니다.

완성된 실행 파일은 기존 파일명과의 호환성을 위해 `dist\GallerySlideshow.exe`로 생성됩니다. 앱에 표시되는 이름은 Extended Gallery입니다. 빌드 결과물은 `.gitignore`에서 제외됩니다. 저작권자는 GitHub Releases나 Actions artifact로 배포할 수 있으며, 다른 사용자의 재배포에는 [LICENSE](LICENSE)에 따라 저작권자의 사전 서면 허가가 필요합니다.

Python 경로를 지정하거나 이미 설치된 빌드 도구를 사용하려면 다음과 같이 실행합니다.

```powershell
.\scripts\build_exe.ps1 -PythonExe "C:\Path\To\python.exe" -SkipInstall
```

## 테스트

오류 처리, 폴더 선택, 키보드 입력, UI 배치, 빌드 실패 처리를 검사하는 회귀 테스트:

```powershell
python -m unittest discover -s tests -v
```

GUI를 띄우지 않는 자체 테스트:

```powershell
python gallery_app.py --self-test
```

GUI 초기화까지 짧게 확인:

```powershell
python gallery_app.py --smoke-test-gui
```

`gallery_checks.py`의 진단은 최적화된 EXE에서도 검사가 제거되지 않도록 명시적인 조건 검사를 사용합니다. 창 모드 EXE의 결과는 JSON 파일로도 확인할 수 있습니다.

```powershell
python -OO gallery_app.py --self-test
python gallery_app.py --smoke-test-gui --test-report "$env:TEMP\gallery-gui-result.json"
```

GitHub Actions는 push와 pull request에서 회귀 테스트, 자체 테스트, 최적화 진단, GUI 테스트를 실행합니다. Actions에서 CI를 수동 실행하면 EXE 빌드와 EXE 진단도 실행하고 결과물을 artifact로 제공합니다.

## GitHub에 올리기

저장소 생성 설정, 현재 프로젝트의 업로드 명령, 오류 확인 방법은 [GitHub 업로드 안내](GITHUB_UPLOAD_COMMANDS.md)에 정리되어 있습니다.

## 라이선스

Copyright © 2026 noobcoderbkr.

이 프로젝트에는 [Extended-Gallery Non-Commercial, No-Redistribution License](LICENSE)가 적용됩니다.

- 비상업적 사용과 개인적인 수정만 허용합니다.
- 상업적 사용에는 저작권자의 사전 서면 허가가 필요합니다.
- 원본과 수정본 모두 소스 코드·실행 파일의 전체 또는 일부를 재배포하려면 저작권자의 사전 서면 허가가 필요합니다.
- 원저작자의 저작권 표시와 라이선스 내용을 유지해야 합니다.

GitHub 약관에 따른 열람·fork 권한과 관련 법률상 제한할 수 없는 권리는 유지됩니다. 타사 구성요소에는 각각의 라이선스가 적용됩니다. 정확한 허용 범위와 조건은 영문 [LICENSE](LICENSE)를 확인하세요.
