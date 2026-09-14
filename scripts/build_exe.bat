@echo off
setlocal

if "%PYTHON_EXE%"=="" (
    set "PYTHON_EXE=python"
)

echo Using Python: %PYTHON_EXE%
"%PYTHON_EXE%" "%~dp0build_exe.py" %*
exit /b %errorlevel%
