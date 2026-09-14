@echo off
setlocal
cd /d "%~dp0.."

if "%PYTHON_EXE%"=="" (
    set "PYTHON_EXE=python"
)

echo Using Python: %PYTHON_EXE%
"%PYTHON_EXE%" -m pip install -r requirements.txt
"%PYTHON_EXE%" -m PyInstaller ^
    --noconfirm ^
    --clean ^
    --onefile ^
    --windowed ^
    --optimize 2 ^
    --name GallerySlideshow ^
    --exclude-module numpy ^
    --exclude-module pandas ^
    --exclude-module matplotlib ^
    gallery_app.py

echo.
echo EXE created: %CD%\dist\GallerySlideshow.exe
