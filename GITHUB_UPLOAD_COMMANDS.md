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

아래 명령은 GitHub 아이디가 `noobcoderbkr`이고, 저장소 이름이 `Extended-Gallery`일 때 사용하는 명령입니다.

```powershell
git remote add origin https://github.com/noobcoderbkr/Extended-Gallery.git
git push -u origin main
```

이미 `origin`이 등록되어 있으면 아래 명령을 사용하세요.

```powershell
git remote set-url origin https://github.com/noobcoderbkr/Extended-Gallery.git
git push -u origin main
```

## origin 오류가 날 때

이미 `origin`이 등록되어 있다는 오류가 나오면 아래 명령을 사용하세요.

```powershell
git remote set-url origin https://github.com/YOUR_NAME/Extended-Gallery.git
git push -u origin main
```

## Repository not found 오류가 날 때

아래 오류가 나오면 GitHub에 해당 저장소가 아직 없거나, 현재 로그인한 계정에 접근 권한이 없는 상태입니다.

```text
remote: Repository not found.
fatal: repository 'https://github.com/noobcoderbkr/Extended-Gallery.git/' not found
```

해결 방법:

1. GitHub에 로그인합니다.
2. 새 저장소를 만듭니다.
3. Owner는 `noobcoderbkr`, Repository name은 `Extended-Gallery`로 설정합니다.
4. `Add a README file`, `.gitignore`, `license`는 체크하지 않습니다.
5. 저장소를 만든 뒤 아래 명령을 다시 실행합니다.

```powershell
cd "C:\git\Extended Gallery"
git push -u origin main
```

저장소 이름을 다르게 만들었다면 원격 주소를 그 이름에 맞게 바꿔야 합니다.

```powershell
git remote set-url origin https://github.com/noobcoderbkr/저장소이름.git
git push -u origin main
```

## 올리기 전에 확인하면 좋은 명령

```powershell
git status
```

`nothing to commit` 또는 커밋할 파일 목록이 정상적으로 보이면 준비가 된 상태입니다.
