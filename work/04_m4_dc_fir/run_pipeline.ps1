param(
    [string]$Python = "D:\python3.12.3\python.exe",
    [string]$Vivado = "E:\vivado\Vivado\2019.1\bin\vivado.bat"
)
$ErrorActionPreference = "Stop"
$M4Dir = Split-Path -Parent $MyInvocation.MyCommand.Path
& $Python (Join-Path $M4Dir "tools\run_pipeline.py") --vivado $Vivado
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
