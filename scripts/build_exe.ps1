param(
    [string]$PythonExe = $env:PYTHON_EXE
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
Set-Location $ProjectRoot

if ([string]::IsNullOrWhiteSpace($PythonExe)) {
    $PythonExe = "python"
}

Write-Host "Using Python: $PythonExe"
& $PythonExe -m pip install -r requirements.txt
& $PythonExe -m PyInstaller `
    --noconfirm `
    --clean `
    --onefile `
    --windowed `
    --optimize 2 `
    --name GallerySlideshow `
    --exclude-module numpy `
    --exclude-module pandas `
    --exclude-module matplotlib `
    gallery_app.py

Write-Host ""
Write-Host "EXE created: $ProjectRoot\dist\GallerySlideshow.exe"
