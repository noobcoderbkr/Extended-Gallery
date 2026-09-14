@echo off
setlocal
cd /d "%~dp0.."

if "%PYTHON_EXE%"=="" (
    set "PYTHON_EXE=python"
)

"%PYTHON_EXE%" gallery_app.py %*
