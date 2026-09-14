# GitHub 업로드 명령어

아래 명령은 이 프로젝트 폴더를 GitHub 저장소에 처음 올릴 때 사용하는 PowerShell 명령어입니다.

## 1. GitHub에서 새 저장소 만들기

GitHub에서 새 repository를 만들고, 저장소 이름은 공백 없이 `Extended-Gallery`처럼 지정하는 것을 권장합니다.

새 저장소를 만들 때 `Add a README file`은 체크하지 마세요. 이 프로젝트에는 이미 `README.md`가 들어 있습니다.

## 2. 프로젝트 폴더로 이동하기

```powershell
cd "C:\git\Extended Gallery"
```

## 3. Git 저장소 초기화하기

```powershell
git init
git add .
git commit -m "Initial commit"
git branch -M main
```

## 4. GitHub 저장소 연결하고 올리기

`YOUR_NAME`을 본인의 GitHub 아이디로 바꿔서 실행하세요.

```powershell
git remote add origin https://github.com/YOUR_NAME/Extended-Gallery.git
git push -u origin main
```

예를 들어 GitHub 아이디가 `violet123`이면 아래처럼 입력합니다.

```powershell
git remote add origin https://github.com/violet123/Extended-Gallery.git
git push -u origin main
```

## origin 오류가 날 때

이미 `origin`이 등록되어 있다는 오류가 나오면 아래 명령을 사용하세요.

```powershell
git remote set-url origin https://github.com/YOUR_NAME/Extended-Gallery.git
git push -u origin main
```

## 올리기 전에 확인하면 좋은 명령

```powershell
git status
```

`nothing to commit` 또는 커밋할 파일 목록이 정상적으로 보이면 준비가 된 상태입니다.
