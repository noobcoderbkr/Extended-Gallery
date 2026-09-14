param(
    [string]$PythonExe = $env:PYTHON_EXE,
    [switch]$SkipInstall
)

$ErrorActionPreference = "Stop"

if ([string]::IsNullOrWhiteSpace($PythonExe)) {
    $PythonExe = "python"
}

Write-Host "Using Python: $PythonExe"
$BuildArguments = @()
if ($SkipInstall) {
    $BuildArguments += "--skip-install"
}
& $PythonExe (Join-Path $PSScriptRoot "build_exe.py") @BuildArguments
exit $LASTEXITCODE
