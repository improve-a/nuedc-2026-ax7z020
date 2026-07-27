$ErrorActionPreference='Stop'
foreach($n in @('M2_RUN_ID','M2_BUILD_ROOT','M2_LOG_ROOT')){if([string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($n))){throw "$n required"}}
$M2Root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$Vivado='E:\vivado\Vivado\2019.1\bin\vivado.bat'
if(-not(Test-Path -LiteralPath $Vivado -PathType Leaf)){throw "Tool missing $Vivado"}
function Invoke-Vivado([string]$script,[string]$log){
    & $Vivado -mode batch -nojournal -nolog -source $script 2>&1 | Tee-Object -FilePath $log
    if($LASTEXITCODE -ne 0){throw "Vivado failed exit=$LASTEXITCODE log=$log"}
}
$packageLog=Join-Path $env:M2_LOG_ROOT 'M2C_IP_PACKAGE.log'
Invoke-Vivado (Join-Path $PSScriptRoot 'package_m2_ip.tcl') $packageLog
if(-not(Select-String -LiteralPath $packageLog -SimpleMatch 'M2C_IP_PACKAGE_PASS')){throw 'Missing IP package PASS'}
$createLog=Join-Path $env:M2_LOG_ROOT 'M2C_CREATE_PROJECT.log'
Invoke-Vivado (Join-Path $PSScriptRoot 'create_m2_project.tcl') $createLog
foreach($marker in @('M2C_PS7_CONFIG_PASS','M2C_DMA_CONFIG_PASS','M2C_ADDRESS_MAP_PASS','M2C_CLOCK_RESET_PASS','M2C_BD_VALIDATE_PASS','M2C_PROJECT_CREATE_PASS')){
    if(-not(Select-String -LiteralPath $createLog -SimpleMatch $marker)){throw "Missing $marker"}
    Set-Content -LiteralPath (Join-Path $env:M2_LOG_ROOT "$marker.txt") -Value $marker -Encoding ascii
}
Set-Content -LiteralPath (Join-Path $env:M2_LOG_ROOT 'M2C_IP_PACKAGE_PASS.txt') -Value 'M2C_IP_PACKAGE_PASS' -Encoding ascii
Set-Content -LiteralPath (Join-Path $env:M2_LOG_ROOT 'M2C_ALL_PASS.txt') -Value 'M2C_ALL_PASS' -Encoding ascii
Write-Output 'M2C_ALL_PASS'
