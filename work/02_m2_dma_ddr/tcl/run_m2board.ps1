$ErrorActionPreference='Stop'
foreach($n in @('M2_RUN_ID','M2_BUILD_ROOT','M2_SDK_ROOT','M2_LOG_ROOT')){if([string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($n))){throw "$n required"}}
$Xsct='E:\vivado\SDK\2019.1\bin\xsct.bat';$capture=Join-Path $PSScriptRoot 'capture_m2_com4.ps1';$launch=Join-Path $PSScriptRoot 'program_m2_and_run.tcl'
$capOut=Join-Path $env:M2_LOG_ROOT 'M2_BOARD_CAPTURE_process.log';$capErr=Join-Path $env:M2_LOG_ROOT 'M2_BOARD_CAPTURE_process.err';$jtagOut=Join-Path $env:M2_LOG_ROOT 'M2_BOARD_JTAG.log';$jtagErr=Join-Path $env:M2_LOG_ROOT 'M2_BOARD_JTAG.err'
$cap=Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',$capture) -RedirectStandardOutput $capOut -RedirectStandardError $capErr
$ready=Join-Path $env:M2_LOG_ROOT '.capture_ready';$deadline=[DateTime]::UtcNow.AddSeconds(20)
while(-not(Test-Path -LiteralPath $ready)-and-not$cap.HasExited-and[DateTime]::UtcNow-lt$deadline){Start-Sleep -Milliseconds 100}
if(-not(Test-Path -LiteralPath $ready)){if(-not$cap.HasExited){Stop-Process -Id $cap.Id};throw "COM4 capture did not become ready: $(Get-Content $capErr -Raw -ErrorAction SilentlyContinue)"}
$jtag=Start-Process $Xsct -WindowStyle Hidden -PassThru -ArgumentList @($launch) -RedirectStandardOutput $jtagOut -RedirectStandardError $jtagErr
if(-not$jtag.WaitForExit(120000)){Stop-Process -Id $jtag.Id;throw 'Current M2 XSCT launch timed out'}
$jtag.Refresh();$jtagText=Get-Content $jtagOut -Raw
if(($null-ne$jtag.ExitCode-and$jtag.ExitCode-ne0)-or$jtagText-notmatch'M2_JTAG_PROGRAM_AND_RUN_STARTED'){throw "JTAG launch failed exit=$($jtag.ExitCode)"}
if(-not$cap.WaitForExit(320000)){Stop-Process -Id $cap.Id;throw 'Current M2 UART capture timed out'}
$cap.Refresh();$capText=Get-Content $capOut -Raw
if(($null-ne$cap.ExitCode-and$cap.ExitCode-ne0)-or$capText-notmatch'M2_UART_CAPTURE_DONE'){throw "UART capture failed exit=$($cap.ExitCode): $(Get-Content $capErr -Raw -ErrorAction SilentlyContinue)"}
$uart=Join-Path $env:M2_LOG_ROOT 'M2_BOARD_UART_decoded.txt';$text=Get-Content -LiteralPath $uart -Raw
if($text-match'M2_BOARD_FAIL'){throw 'Board application reported M2_BOARD_FAIL'}
$required=@('M2_SW_BOOT','M2E_DDR_ADDRESS_RANGE_PASS','M2E_DDR_SLOT_ISOLATION_PASS','M2E_DDR_CPU_RW_PASS','M2_DMA_INIT_PASS','M2_POLLING_MATRIX_PASS cases=48 words=36068','M2E_POLLING_PASS','M2F_GIC_INIT_PASS','M2F_ERROR_HANDLER_LOGIC_PASS','M2F_IRQ_MATRIX_PASS cases=16 words=17484','M2F_ALL_PASS','M2G_PINGPONG_PASS packets=100 words=25700','M2G_MAX_PACKET_STRESS_PASS packets=16 words=65536','M2G_STOP_RESTART_PASS','M2G_TIMEOUT_DETECTED','M2G_TIMEOUT_RECOVERY_PASS')
foreach($m in $required){if(-not$text.Contains($m)){throw "UART marker missing: $m"}}
Set-Content -LiteralPath (Join-Path $env:M2_LOG_ROOT 'M2E_ALL_PASS.txt') -Value 'M2E_ALL_PASS' -Encoding ascii
Set-Content -LiteralPath (Join-Path $env:M2_LOG_ROOT 'M2F_ALL_PASS.txt') -Value 'M2F_ALL_PASS' -Encoding ascii
if($text.Contains('M2_BOARD_PASS')){
    foreach($m in @('M2G_DMA_ERROR_IRQ_PASS','M2G_DMA_ERROR_RECOVERY_PASS','M2G_ALL_PASS')){if(-not$text.Contains($m)){throw "Full board marker missing $m"}}
    Set-Content -LiteralPath (Join-Path $env:M2_LOG_ROOT 'M2G_ALL_PASS.txt') -Value 'M2G_ALL_PASS' -Encoding ascii
    Set-Content -LiteralPath (Join-Path $env:M2_LOG_ROOT 'M2_BOARD_PASS.txt') -Value 'M2_BOARD_PASS' -Encoding ascii
    Write-Output 'M2_BOARD_PASS'
}elseif($text.Contains('M2_BOARD_CORE_PASS')-and$text.Contains('M2G_DMA_ERROR_IRQ_NOT_OBSERVED')-and$text.Contains('M2_PARTIAL')){
    Set-Content -LiteralPath (Join-Path $env:M2_LOG_ROOT 'M2G_DMA_ERROR_IRQ_NOT_OBSERVED.txt') -Value 'M2G_DMA_ERROR_IRQ_NOT_OBSERVED' -Encoding ascii
    Set-Content -LiteralPath (Join-Path $env:M2_LOG_ROOT 'M2_BOARD_CORE_PASS.txt') -Value 'M2_BOARD_CORE_PASS' -Encoding ascii
    Set-Content -LiteralPath (Join-Path $env:M2_LOG_ROOT 'M2_PARTIAL.txt') -Value 'M2_PARTIAL' -Encoding ascii
    Write-Output 'M2_BOARD_CORE_PASS';Write-Output 'M2_PARTIAL'
}else{throw 'No accepted board terminal marker'}
