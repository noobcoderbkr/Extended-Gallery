# Python Gallery Slideshow

Tkinter와 Pillow로 만든 가벼운 사진 갤러리/슬라이드쇼 프로그램입니다. 사진 폴더를 최대 5개까지 선택해서 여러 폴더의 이미지를 한 번에 볼 수 있습니다.

## 개발 목적

이 프로그램은 여러 위치에 나뉘어 저장된 사진을 복잡한 사진 관리 프로그램 없이 빠르게 감상하기 위해 만들었습니다. 일반 이미지 뷰어는 보통 한 폴더를 기준으로 사진을 보여주기 때문에, 날짜별·행사별·작업별로 폴더가 나뉘어 있으면 폴더를 계속 바꿔 열어야 합니다. Python Gallery Slideshow는 최대 5개의 폴더를 한 번에 선택해 여러 폴더의 이미지를 하나의 목록처럼 이어서 볼 수 있도록 하는 데 목적이 있습니다.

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

## 폴더 구조

```text
.
├── .github/
│   └── workflows/
│       └── ci.yml
├── scripts/
│   ├── build_exe.bat
│   ├── build_exe.ps1
│   └── run_app.bat
├── .gitattributes
├── .gitignore
├── gallery_app.py
├── README.md
└── requirements.txt
```

## 실행 방법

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

## 사용 방법

1. `폴더 열기` 버튼을 누르거나 `O` 키를 누릅니다.
2. 첫 번째 사진 폴더를 선택합니다.
3. 다른 폴더도 추가할지 묻는 창에서 `예`를 누르면 폴더를 더 선택할 수 있습니다.
4. 최대 5개 폴더까지 선택하면 프로그램이 선택한 폴더들의 이미지를 합쳐서 보여줍니다.

## 단축키

| 기능 | 키 |
| --- | --- |
| 폴더 열기 | `O` |
| 시작 / 일시정지 | `Space` |
| 정지 | `S` |
| 이전 / 다음 | `Left`, `Right` |
| 랜덤 토글 | `R` |
| 전체화면 전환 | `F`, `Esc` |
| 넘김 시간 조절 | `+`, `-` |
| 닫기 | `Q` |

## EXE 빌드

PowerShell:

```powershell
.\scripts\build_exe.ps1
```

CMD:

```bat
scripts\build_exe.bat
```

완성된 실행 파일은 `dist\GallerySlideshow.exe`에 생성됩니다. 빌드 결과물은 GitHub 저장소에 직접 커밋하지 말고, GitHub Releases나 Actions artifact로 배포하는 것을 권장합니다.

## 테스트

GUI를 띄우지 않는 자체 테스트:

```powershell
python gallery_app.py --self-test
```

GUI 초기화까지 짧게 확인:

```powershell
python gallery_app.py --smoke-test-gui
```

## GitHub에 올리기

GitHub에서 새 저장소를 만든 뒤, PowerShell에서 아래 명령을 실행하세요. 저장소 이름은 공백 없이 `Extended-Gallery`처럼 만드는 것을 권장합니다.

```powershell
cd "C:\git\Extended Gallery"

git init
git add .
git commit -m "Initial commit"
git branch -M main
git remote add origin https://github.com/YOUR_NAME/Extended-Gallery.git
git push -u origin main
```

`YOUR_NAME`과 저장소 주소는 본인의 GitHub 계정/저장소 주소로 바꾸면 됩니다.

이미 `origin`이 등록되어 있다는 오류가 나오면 아래 명령으로 주소를 바꾼 뒤 다시 올리면 됩니다.

```powershell
git remote set-url origin https://github.com/YOUR_NAME/Extended-Gallery.git
git push -u origin main
```
