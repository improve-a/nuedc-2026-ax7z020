param(
    [string]$RepoRoot = "",
    [string]$VivadoRoot = "E:\vivado\Vivado\2019.1",
    [string]$RunId = "",
    [int]$ToolTimeoutSeconds = 120
)

$ErrorActionPreference = 'Stop'
# Codex can expose both `Path` and `PATH` in the Windows environment block.
# Windows PowerShell Start-Process treats those case-insensitive names as a
# duplicate dictionary key, so normalize them before launching Vivado tools.
$processPath = [Environment]::GetEnvironmentVariable('Path',[EnvironmentVariableTarget]::Process)
[Environment]::SetEnvironmentVariable('PATH',$null,[EnvironmentVariableTarget]::Process)
[Environment]::SetEnvironmentVariable('Path',$processPath,[EnvironmentVariableTarget]::Process)
if ([string]::IsNullOrWhiteSpace($RepoRoot)) {
    $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
}
$RepoRoot = (Resolve-Path -LiteralPath $RepoRoot).Path
$m3 = Join-Path $RepoRoot 'work\03_m3_an9238_acquisition'
if ([string]::IsNullOrWhiteSpace($RunId)) {
    $RunId = 'dev_m3_sim_{0}' -f (Get-Date -Format 'yyyyMMdd_HHmmss_fff')
}

$xvlog = Join-Path $VivadoRoot 'bin\xvlog.bat'
$xelab = Join-Path $VivadoRoot 'bin\xelab.bat'
$xsim = Join-Path $VivadoRoot 'bin\xsim.bat'
foreach ($tool in @($xvlog,$xelab,$xsim)) {
    if (-not (Test-Path -LiteralPath $tool)) { throw "Vivado 2019.1 tool missing: $tool" }
}

$simRoot = [System.IO.Path]::GetFullPath((Join-Path $m3 'generated\sim'))
$generatedRoot = [System.IO.Path]::GetFullPath((Join-Path $m3 'generated'))
if (-not $simRoot.StartsWith($generatedRoot + [System.IO.Path]::DirectorySeparatorChar,[System.StringComparison]::OrdinalIgnoreCase)) {
    throw "Unsafe simulation directory: $simRoot"
}
if (Test-Path -LiteralPath $simRoot) { Remove-Item -LiteralPath $simRoot -Recurse -Force }
New-Item -ItemType Directory -Path $simRoot | Out-Null
Set-Content -LiteralPath (Join-Path $simRoot '.m3_generated_sim') -Value $RunId -Encoding ASCII

function Assert-NoSimulationProcess([string]$Phase) {
    $residual = @(Get-Process xvlog,xelab,xsim -ErrorAction SilentlyContinue)
    if ($residual.Count -ne 0) {
        $details = ($residual | ForEach-Object { "$($_.ProcessName):$($_.Id)" }) -join ','
        throw "Vivado simulation process present phase=$Phase processes=$details"
    }
}

function Invoke-Checked([string]$Exe,[string[]]$Arguments,[string]$LogName) {
    $stdout = Join-Path $simRoot "${LogName}.stdout.tmp"
    $stderr = Join-Path $simRoot "${LogName}.stderr.tmp"
    $launchExe = $Exe
    $launchArguments = $Arguments
    if ([IO.Path]::GetExtension($Exe) -ieq '.bat') {
        $launchExe = $env:ComSpec
        $launchArguments = @('/d','/s','/c',('call ' + $Exe + ' ' + ($Arguments -join ' ')))
    }
    $process = Start-Process -FilePath $launchExe -ArgumentList $launchArguments -PassThru -WindowStyle Hidden `
        -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    if (-not $process.WaitForExit($ToolTimeoutSeconds * 1000)) {
        Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
        throw "$([IO.Path]::GetFileName($Exe)) timeout after ${ToolTimeoutSeconds}s log=$LogName"
    }
    $process.WaitForExit()
    $process.Refresh()
    $output = @()
    if (Test-Path -LiteralPath $stdout) { $output += Get-Content -LiteralPath $stdout }
    if (Test-Path -LiteralPath $stderr) { $output += Get-Content -LiteralPath $stderr }
    $exitCode = $process.ExitCode
    if ([string]::IsNullOrWhiteSpace([string]$exitCode)) {
        $severityFailure = @($output | Where-Object { $_ -match '^(ERROR:|FATAL:|Fatal:)' }).Count -ne 0
        $exitCode = if ($severityFailure) { 1 } else { 0 }
    }
    $output | Set-Content -LiteralPath (Join-Path $simRoot $LogName) -Encoding UTF8
    Remove-Item -LiteralPath $stdout,$stderr -Force -ErrorAction SilentlyContinue
    $output | Write-Output
    if ($exitCode -ne 0) { throw "$([IO.Path]::GetFileName($Exe)) failed exit=$exitCode log=$LogName" }
    return ,$output
}

$xpmRoot = Join-Path $VivadoRoot 'data\ip\xpm'
$sources = @(
    (Join-Path $xpmRoot 'xpm_memory\hdl\xpm_memory.sv'),
    (Join-Path $xpmRoot 'xpm_fifo\hdl\xpm_fifo.sv'),
    (Join-Path $xpmRoot 'xpm_cdc\hdl\xpm_cdc.sv'),
    (Join-Path $m3 'rtl\m3_pkg.sv'),
    (Join-Path $m3 'rtl\adc_reset_sync.sv'),
    (Join-Path $m3 'rtl\cdc_toggle_sync.sv'),
    (Join-Path $m3 'rtl\cdc_snapshot.sv'),
    (Join-Path $m3 'rtl\adc_clocking.sv'),
    (Join-Path $m3 'rtl\an9767_ctrl_cdc.sv'),
    (Join-Path $m3 'rtl\an9767_test_source.sv'),
    (Join-Path $m3 'rtl\an9767_dac1_interface.sv'),
    (Join-Path $m3 'rtl\adc_test_source.sv'),
    (Join-Path $m3 'rtl\adc_input_capture.sv'),
    (Join-Path $m3 'rtl\adc_async_fifo.sv'),
    (Join-Path $m3 'rtl\sample_format.sv'),
    (Join-Path $m3 'rtl\adc_debug_packetizer.sv'),
    (Join-Path $m3 'rtl\m3_dma_source_mux.sv'),
    (Join-Path $m3 'rtl\m3_capture_controller.sv'),
    (Join-Path $m3 'rtl\m3_ctrl_regs.sv'),
    (Join-Path $m3 'rtl\m3_top.sv'),
    (Join-Path $m3 'sim\models\ad9238_behavioral_model.sv'),
    (Join-Path $m3 'sim\tb\tb_sample_format_exhaustive.sv'),
    (Join-Path $m3 'sim\tb\tb_m3_dma_source_mux.sv'),
    (Join-Path $m3 'sim\tb\tb_adc_debug_packetizer.sv'),
    (Join-Path $m3 'sim\tb\tb_packetizer_lengths.sv'),
    (Join-Path $m3 'sim\tb\tb_packetizer_negative.sv'),
    (Join-Path $m3 'sim\tb\tb_adc_input_capture.sv'),
    (Join-Path $m3 'sim\tb\tb_adc_async_fifo.sv'),
    (Join-Path $m3 'sim\tb\tb_m3_ctrl_regs.sv'),
    (Join-Path $m3 'sim\tb\tb_capture_controller_negative.sv'),
    (Join-Path $m3 'sim\tb\tb_cdc_toggle_sync.sv'),
    (Join-Path $m3 'sim\tb\tb_cdc_snapshot.sv'),
    (Join-Path $m3 'sim\tb\tb_an9767_test_source.sv'),
    (Join-Path $m3 'sim\tb\tb_an9767_dac1_interface.sv'),
    (Join-Path $m3 'sim\tb\tb_an9767_ctrl_cdc.sv'),
    (Join-Path $m3 'sim\tb\tb_m3_an9767_integration.sv'),
    (Join-Path $m3 'sim\tb\tb_m3_integration.sv')
)
foreach ($source in $sources) { if (-not (Test-Path -LiteralPath $source)) { throw "Simulation source missing: $source" } }

Push-Location $simRoot
try {
    Assert-NoSimulationProcess 'before_compile'
    $compileArgs = @('--sv') + $sources
    Invoke-Checked $xvlog $compileArgs 'compile_sv.txt' | Out-Null
    Invoke-Checked $xvlog @((Join-Path $VivadoRoot 'data\verilog\src\glbl.v')) 'compile_glbl.txt' | Out-Null

    $tests = [ordered]@{
        tb_sample_format_exhaustive = 'M3_SAMPLE_FORMAT_EXHAUSTIVE_PASS'
        tb_m3_dma_source_mux = 'M3_DMA_SOURCE_MUX_PASS'
        tb_adc_debug_packetizer = 'M3_PACKETIZER_TRANSIENT_EMPTY_AND_STALL_PASS'
        tb_packetizer_negative = 'M3_PACKETIZER_NEGATIVE_AND_RECOVERY_PASS'
        tb_adc_input_capture = 'M3_ADC_INPUT_CAPTURE_PASS'
        tb_m3_ctrl_regs = 'M3_CTRL_REGS_AXI_PASS'
        tb_capture_controller_negative = 'M3_CAPTURE_CONTROLLER_NEGATIVE_PASS'
        tb_cdc_toggle_sync = 'M3_CDC_TOGGLE_ASYMMETRIC_RESET_PASS'
        tb_cdc_snapshot = 'M3_CDC_SNAPSHOT_PASS'
        tb_an9767_test_source = 'M3_AN9767_TEST_SOURCE_PASS'
        tb_an9767_dac1_interface = 'M3_AN9767_DAC1_INTERFACE_PASS'
        tb_an9767_ctrl_cdc = 'M3_AN9767_CTRL_CDC_PASS'
        tb_m3_an9767_integration = 'M3_AN9767_INTEGRATION_PASS'
        tb_packetizer_length_2 = 'M3_PACKETIZER_LENGTH_PASS LENGTH=2'
        tb_packetizer_length_4 = 'M3_PACKETIZER_LENGTH_PASS LENGTH=4'
        tb_packetizer_length_16 = 'M3_PACKETIZER_LENGTH_PASS LENGTH=16'
        tb_packetizer_length_258 = 'M3_PACKETIZER_LENGTH_PASS LENGTH=258'
        tb_packetizer_length_1024 = 'M3_PACKETIZER_LENGTH_PASS LENGTH=1024'
        tb_packetizer_length_4096 = 'M3_PACKETIZER_LENGTH_PASS LENGTH=4096'
        tb_packetizer_length_8192 = 'M3_PACKETIZER_LENGTH_PASS LENGTH=8192'
        tb_adc_async_fifo_47 = 'M3_ADC_ASYNC_FIFO_PASS ADC_MHZ=47'
        tb_adc_async_fifo_49 = 'M3_ADC_ASYNC_FIFO_PASS ADC_MHZ=49'
        tb_adc_async_fifo_50 = 'M3_ADC_ASYNC_FIFO_PASS ADC_MHZ=50'
        tb_adc_async_fifo_51 = 'M3_ADC_ASYNC_FIFO_PASS ADC_MHZ=51'
        tb_adc_async_fifo_53 = 'M3_ADC_ASYNC_FIFO_PASS ADC_MHZ=53'
        tb_m3_integration = 'M3_INTEGRATION_COUNTER_258_PASS'
    }

    $passed = @()
    foreach ($entry in $tests.GetEnumerator()) {
        $top = $entry.Key
        $sentinel = $entry.Value
        Invoke-Checked $xelab @('-debug','typical','-L','unisims_ver','-top',$top,'-top','glbl','-snapshot',$top) "${top}_xelab.txt" | Out-Null
        $simOutput = Invoke-Checked $xsim @($top,'-runall','-log',"${top}_xsim.log") "${top}_console.txt"
        $simText = $simOutput -join "`n"
        if ($simText -match '(?m)^Fatal:' -or $simText -match '(?m)^ERROR:') {
            throw "Simulation severity failure in $top"
        }
        if ($simText -notmatch [regex]::Escape($sentinel)) {
            throw "PASS sentinel missing for ${top}: $sentinel"
        }
        Assert-NoSimulationProcess "after_$top"
        Write-Output "SIM_PASS top=$top sentinel=$sentinel"
        $passed += "$top=$sentinel"
    }
} finally {
    Pop-Location
}

$evidence = Join-Path $m3 "reports\evidence\M3_${RunId}_SIM_PASS.txt"
$sourceHashes = $sources | Where-Object { $_ -like "$m3*" } | ForEach-Object {
    $relative=$_.Substring($RepoRoot.Length+1).Replace('\','/')
    "$relative=$((Get-FileHash -Algorithm SHA256 -LiteralPath $_).Hash)"
}
@(
    "RUN_ID=$RunId"
    "TOOL=Vivado Simulator 2019.1"
    "TOOL_TIMEOUT_SECONDS=$ToolTimeoutSeconds"
    'RESIDUAL_PROCESS_CHECK=PASS'
    "TEST_COUNT=$($passed.Count)"
    $passed
    'SOURCE_SHA256_BEGIN'
    $sourceHashes
    'SOURCE_SHA256_END'
    'M3_UNIT_ALL_PASS'
    'M3_INTEGRATION_SIM_PASS'
) | Set-Content -LiteralPath $evidence -Encoding UTF8

Write-Output "M3_UNIT_ALL_PASS"
Write-Output "M3_INTEGRATION_SIM_PASS"
Write-Output "EVIDENCE=$evidence"
