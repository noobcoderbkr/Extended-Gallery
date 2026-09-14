# GitHub 업로드 안내

대상 폴더: `C:\git\Extended Gallery`

저장소: `https://github.com/noobcoderbkr/Extended-Gallery.git`

## 저장소 생성

1. GitHub에서 Owner를 `noobcoderbkr`, Repository name을 `Extended-Gallery`로 설정합니다.
2. 공개하려면 Public, 비공개로 관리하려면 Private을 선택합니다.
3. README는 Off, .gitignore와 license는 추가하지 않고 빈 저장소를 생성합니다. 로컬에 이미 파일과 커밋이 있습니다.

Description 예시:

```text
A lightweight Python photo slideshow viewer supporting up to five folders, random playback, and fullscreen viewing.
```

## 현재 프로젝트 올리기

이 폴더는 이미 Git 초기화, `main` 브랜치, `origin` 설정을 마친 상태입니다. 아래 명령으로 수정 내용을 확인하고 커밋한 뒤 올립니다.

```powershell
cd "C:\git\Extended Gallery"
git status
git diff --stat
git add .
git commit -m "Fix slideshow errors and verify Windows builds"
git push -u origin main
```

수정 내용이 이미 커밋되어 `nothing to commit`으로 표시되면 `git push -u origin main`만 실행하면 됩니다. EXE와 빌드 임시 파일은 `.gitignore`로 제외됩니다.

## 원격 주소 확인

```powershell
git remote -v
```

주소가 다르거나 잘못 등록되어 있을 때:

```powershell
git remote set-url origin https://github.com/noobcoderbkr/Extended-Gallery.git
```

`origin`이 없는 새 로컬 저장소에서만 다음 명령을 사용합니다.

```powershell
git remote add origin https://github.com/noobcoderbkr/Extended-Gallery.git
```

## 오류 확인

`failed to push some refs`는 요약 메시지입니다. 바로 앞줄의 구체적인 오류를 확인해야 합니다.

- `Repository not found`: 저장소 생성 여부, 주소, 인증된 GitHub 계정의 접근 권한을 확인합니다. Private 저장소는 권한이 있는 계정으로 인증해야 합니다.
- `src refspec main does not match any`: `git log -1`과 `git branch --show-current`로 커밋과 브랜치를 확인합니다. 현재 준비된 폴더에는 초기 커밋과 `main` 브랜치가 있습니다.
- `non-fast-forward` 또는 `fetch first`: 원격에 별도 커밋이 있는 상태입니다. 아래 읽기 명령으로 이력을 확인하고 원격 변경을 통합한 다음 다시 올립니다.

```powershell
git fetch origin
git log --oneline --graph --all -12
```

저장소 생성 시 README 등을 추가하지 않았다면 원격에 별도 초기 커밋이 생기지 않습니다.
