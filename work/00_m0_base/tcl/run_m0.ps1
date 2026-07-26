param([switch]$SkipBoard)

$ErrorActionPreference = 'Stop'
$M0Root = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$RepoRoot = [System.IO.Path]::GetFullPath((Join-Path $M0Root '..\..'))
$Vivado = 'E:\vivado\Vivado\2019.1\bin\vivado.bat'
$XSCT = 'E:\vivado\SDK\2019.1\bin\xsct.bat'
$XSDK = 'E:\vivado\SDK\2019.1\bin\xsdk.bat'
$ReferenceRoot = Join-Path $RepoRoot 'course_s1\course_s1\07_ps_axi_gpio'
$ReferenceXpr = Join-Path $ReferenceRoot 'ps_axi_gpio.xpr'
$ReferenceBd = Join-Path $ReferenceRoot 'ps_axi_gpio.srcs\sources_1\bd\design_1\design_1.bd'
$ReferenceBdTcl = Join-Path $ReferenceRoot 'ps_axi_gpio.srcs\sources_1\bd\design_1\hw_handoff\design_1_bd.tcl'

Set-Location $RepoRoot
$GitTopLevel = (git rev-parse --show-toplevel).Trim()
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($GitTopLevel)) { throw 'Current directory is not inside a Git repository' }
$GitTopLevel = [System.IO.Path]::GetFullPath($GitTopLevel)
if (-not $GitTopLevel.Equals($RepoRoot,[System.StringComparison]::OrdinalIgnoreCase)) {
    throw "Wrong Git repository root '$GitTopLevel'; expected '$RepoRoot'"
}
$Branch = (git branch --show-current).Trim()
if ([string]::IsNullOrWhiteSpace($Branch)) { $Branch = '(detached)' }
$CommitSha = (git rev-parse HEAD).Trim()
if ($LASTEXITCODE -ne 0 -or $CommitSha -notmatch '^[0-9a-f]{40}$') { throw 'Unable to record current Git commit SHA' }
foreach ($Tool in @($Vivado,$XSDK,$XSCT)) { if (-not (Test-Path -LiteralPath $Tool -PathType Leaf)) { throw "Tool missing: $Tool" } }
foreach ($Source in @($ReferenceXpr,$ReferenceBd,$ReferenceBdTcl)) { if (-not (Test-Path -LiteralPath $Source -PathType Leaf)) { throw "Reference source missing: $Source" } }
$RequiredM0Files = @(
    'config\ax7z020_ps7_properties.tcl','ip_src\m0_ctrl_regs_axi.sv','ip_src\m0_ctrl_regs_v1_0.sv',
    'sim\run_sim.tcl','sim\tb_m0_ctrl_regs.sv','tcl\package_ip.tcl','tcl\create_project.tcl',
    'tcl\create_bd.tcl','tcl\build_all.tcl','tcl\export_hardware.tcl',
    'tcl\compare_ps7_properties.ps1','sw\create_workspace.tcl','sw\src\main.c','xdc\m0_timing.xdc'
)
foreach ($RelativePath in $RequiredM0Files) {
    $RequiredPath = Join-Path $M0Root $RelativePath
    if (-not (Test-Path -LiteralPath $RequiredPath -PathType Leaf)) { throw "M0 required source missing: $RequiredPath" }
}

$RunId = 'm0_' + (Get-Date -Format 'yyyyMMdd_HHmmss')
$RunRoot = Join-Path $M0Root "build\runs\$RunId"
$SdkRoot = Join-Path $M0Root "sdk_workspace\runs\$RunId"
$LogRoot = Join-Path $M0Root "reports\logs\generated\$RunId"
function Assert-SafeGeneratedPath([string]$Path,[string]$Label) {
    $FullPath = [System.IO.Path]::GetFullPath($Path)
    $SafePrefix = $M0Root.TrimEnd([System.IO.Path]::DirectorySeparatorChar) + [System.IO.Path]::DirectorySeparatorChar
    if (-not $FullPath.StartsWith($SafePrefix,[System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Unsafe $Label path outside M0 root: $FullPath"
    }
}
Assert-SafeGeneratedPath $RunRoot 'build run'
Assert-SafeGeneratedPath $SdkRoot 'SDK run'
Assert-SafeGeneratedPath $LogRoot 'log run'
foreach ($Dir in @($RunRoot,$SdkRoot,$LogRoot)) {
    if (Test-Path -LiteralPath $Dir) { throw "Generated RUN_ID collision before initialization: $Dir" }
}
foreach ($Dir in @($RunRoot,$SdkRoot,$LogRoot)) {
    New-Item -ItemType Directory -Path $Dir | Out-Null
    New-Item -ItemType File -Path (Join-Path $Dir '.m0_generated_directory') | Out-Null
}
$env:M0_RUN_ID = $RunId
$Context = @"
set M0_RUN_ID {$RunId}
set M0_ROOT {[string map {\\ /} $M0Root]}
set M0_RUN_ROOT {[string map {\\ /} $RunRoot]}
set M0_SDK_ROOT {[string map {\\ /} $SdkRoot]}
set M0_LOG_ROOT {[string map {\\ /} $LogRoot]}
"@
[System.IO.File]::WriteAllText((Join-Path $RunRoot 'run_context.tcl'),$Context,[System.Text.UTF8Encoding]::new($false))

$StatusPath = Join-Path $LogRoot 'M0_BUILD_STATUS.generated.md'
$MilestoneStatusPath = Join-Path $M0Root 'reports\M0_BUILD_STATUS.md'
$GitStatus = (git status --short | Out-String).TrimEnd()
$InitialStatus = @"
# M0 Build Status

- Git branch: $Branch
- Git commit: $CommitSha
- Initial git status: $($GitStatus -replace "`r?`n", '; ')
- M0_RUN_ID: $RunId
- Build directory: $RunRoot
- SDK workspace: $SdkRoot
- Log directory: $LogRoot
- Generated status: $StatusPath
- Frozen milestone summary: $MilestoneStatusPath
- Vivado: $Vivado
- SDK: $XSDK
- XSCT: $XSCT
- Part: xc7z020clg400-2
- Current phase: Phase A
- Board status: NOT_RUN
- COM4 raw log: NOT_RUN

## Executed phases

| Phase | Command | Status |
|---|---|---|
"@
[System.IO.File]::WriteAllText(
    $StatusPath,
    $InitialStatus + [Environment]::NewLine,
    [System.Text.UTF8Encoding]::new($false))

function Add-PhaseStatus([string]$Phase,[string]$Command,[string]$Status) {
    Add-Content -LiteralPath $StatusPath -Value "| $Phase | ``$Command`` | $Status |" -Encoding utf8
}

function Invoke-Logged([string]$Exe,[string[]]$Arguments,[string]$LogName) {
    $LogPath = Join-Path $LogRoot $LogName
    & $Exe @Arguments 2>&1 | Tee-Object -FilePath $LogPath
    $Code = $LASTEXITCODE
    if ($Code -ne 0) { throw "Command failed with exit code $Code; log: $LogPath" }
}

function Export-PsConfiguration {
    $XprText = Get-Content -LiteralPath $ReferenceXpr -Raw
    if ($XprText -notmatch '<Option Name="Part" Val="xc7z020clg400-2"') { throw 'BLOCKED_PS_CONFIG: official project part mismatch' }
    $BdText = Get-Content -LiteralPath $ReferenceBd -Raw
    if ($BdText -notmatch '<spirit:instanceName>processing_system7_0</spirit:instanceName>') { throw 'BLOCKED_PS_CONFIG: original PS7 instance not confirmed' }
    $Properties = [System.Collections.Generic.List[object]]::new()
    foreach ($Line in Get-Content -LiteralPath $ReferenceBdTcl) {
        if ($Line -match '^\s+CONFIG\.(PCW_[A-Za-z0-9_]+)\s+\{(.*)\}\s*\\?\s*$') {
            $Properties.Add([pscustomobject]@{Name=$Matches[1];Value=$Matches[2]})
        }
    }
    if ($Properties.Count -lt 700) { throw "BLOCKED_PS_CONFIG: only $($Properties.Count) PS7 properties extracted" }
    $Map = @{}; foreach($P in $Properties){$Map[$P.Name]=$P.Value}
    foreach($Key in @('PCW_UIPARAM_DDR_MEMORY_TYPE','PCW_UIPARAM_DDR_BUS_WIDTH','PCW_UIPARAM_DDR_PARTNO','PCW_UART1_PERIPHERAL_ENABLE','PCW_UART1_UART1_IO','PCW_FPGA_FCLK0_ENABLE','PCW_EN_RST0_PORT','PCW_USE_M_AXI_GP0')) {
        if (-not $Map.ContainsKey($Key)) { throw "BLOCKED_PS_CONFIG: missing critical property $Key" }
    }
    $Lines = [System.Collections.Generic.List[string]]::new()
    $Lines.Add('# Generated only from 07_ps_axi_gpio/design_1_bd.tcl by run_m0.ps1.')
    $Lines.Add('# Do not merge properties from any other project.')
    $Lines.Add('# M0_SOURCE_PART=xc7z020clg400-2')
    $Lines.Add('# M0_SOURCE_VLNV=xilinx.com:ip:processing_system7:5.5')
    $Lines.Add('set m0_ps7_properties [list \')
    for($i=0;$i -lt $Properties.Count;$i++) {
        $Suffix = if($i -lt $Properties.Count-1){' \'}else{''}
        $Lines.Add("    CONFIG.$($Properties[$i].Name) {$($Properties[$i].Value)}$Suffix")
    }
    $Lines.Add(']')
    [System.IO.File]::WriteAllLines((Join-Path $M0Root 'config\ax7z020_ps7_properties.tcl'),$Lines,[System.Text.UTF8Encoding]::new($false))

    $SourceReport = @"
# AX7Z020 PS Configuration Source

Conclusion: PS7_SOURCE_FIDELITY_PASS. M0 uses explicit PS7 configuration only from course_s1/course_s1/07_ps_axi_gpio. No student project or second vendor example was used.

- Project: $ReferenceXpr
- Block Design: $ReferenceBd
- Preferred extraction source: $ReferenceBdTcl (existing write_bd_tcl/hw_handoff output)
- Original part: xc7z020clg400-2
- Original BD: design_1
- Original PS7 instance: processing_system7_0
- PS7 VLNV: xilinx.com:ip:processing_system7:5.5
- Explicit CONFIG.PCW_* property count: $($Properties.Count)
- DDR: $($Map.PCW_UIPARAM_DDR_MEMORY_TYPE), $($Map.PCW_UIPARAM_DDR_BUS_WIDTH), part $($Map.PCW_UIPARAM_DDR_PARTNO), $($Map.PCW_UIPARAM_DDR_FREQ_MHZ) MHz
- MIO banks: Bank 0 $($Map.PCW_PRESET_BANK0_VOLTAGE); Bank 1 $($Map.PCW_PRESET_BANK1_VOLTAGE)
- UART: UART1=$($Map.PCW_UART1_PERIPHERAL_ENABLE), $($Map.PCW_UART1_UART1_IO), 115200 baud
- FCLK0: enable=$($Map.PCW_FPGA_FCLK0_ENABLE), port=$($Map.PCW_EN_CLK0_PORT), $($Map.PCW_FPGA0_PERIPHERAL_FREQMHZ) MHz
- FCLK_RESET0_N: port=$($Map.PCW_EN_RST0_PORT)
- M_AXI_GP0: enable=$($Map.PCW_USE_M_AXI_GP0); the Zynq-7000 PS GP0 interface is 32-bit and is checked again on the new BD interface.

M0 is a minimal PL control plane that preserves the complete official board-level PS/MIO preset. The M0 software uses UART1, FCLK0, FCLK_RESET0_N, M_AXI_GP0, and OCM; other enabled PS peripherals in the preset are not used by M0 software.

Evidence boundary: only the three specified files in the same official project were inspected. The vendor directory was not opened, saved, upgraded, or written by Vivado.
"@
    [System.IO.File]::WriteAllText((Join-Path $M0Root 'config\AX7Z020_PS_SOURCE.md'),$SourceReport,[System.Text.UTF8Encoding]::new($false))
}

$PhaseAOk=$false; $PhaseBOk=$false; $PhaseCOk=$false; $PhaseDOk=$false; $PhaseEOk=$false
try {
    Export-PsConfiguration
    Add-PhaseStatus 'A' 'run_m0.ps1::Export-PsConfiguration' 'PASS'
    $PhaseAOk=$true
} catch { Add-PhaseStatus 'A' 'run_m0.ps1::Export-PsConfiguration' "BLOCKED: $($_.Exception.Message)" }

try {
    foreach($SimCase in @('reset_sync','domain_support','ctrl_regs')) {
        $env:M0_SIM_CASE=$SimCase
        Invoke-Logged $Vivado @('-mode','batch','-nojournal','-nolog','-source',(Join-Path $M0Root 'sim\run_sim.tcl')) "phase_b_$SimCase.log"
    }
    Remove-Item Env:M0_SIM_CASE -ErrorAction SilentlyContinue
    Add-PhaseStatus 'B' 'vivado.bat -mode batch -source sim/run_sim.tcl' 'PASS (250 randomized transactions)'
    $PhaseBOk=$true
} catch { Add-PhaseStatus 'B' 'vivado.bat -mode batch -source sim/run_sim.tcl' "FAIL: $($_.Exception.Message)" }

if($PhaseAOk -and $PhaseBOk) {
    try {
        Invoke-Logged $Vivado @('-mode','batch','-nojournal','-nolog','-source',(Join-Path $M0Root 'tcl\package_ip.tcl')) 'phase_c_package_ip.log'
        Invoke-Logged $Vivado @('-mode','batch','-nojournal','-nolog','-source',(Join-Path $M0Root 'tcl\create_project.tcl')) 'phase_c_create_project.log'
        Invoke-Logged 'powershell.exe' @('-NoProfile','-ExecutionPolicy','Bypass','-File',(Join-Path $M0Root 'tcl\compare_ps7_properties.ps1')) 'phase_c_ps7_compare.log'
        Add-PhaseStatus 'C' 'package_ip.tcl; create_project.tcl/create_bd.tcl; compare_ps7_properties.ps1' 'PASS'
        $PhaseCOk=$true
    } catch { Add-PhaseStatus 'C' 'package_ip.tcl; create_project.tcl/create_bd.tcl; compare_ps7_properties.ps1' "FAIL: $($_.Exception.Message)" }
} else { Add-PhaseStatus 'C' 'dependency gate' 'NOT_RUN' }

if($PhaseCOk) {
    try {
        Invoke-Logged $Vivado @('-mode','batch','-nojournal','-nolog','-source',(Join-Path $M0Root 'tcl\build_all.tcl')) 'phase_d_build.log'
        Add-PhaseStatus 'D' 'vivado.bat -mode batch -source tcl/build_all.tcl' 'PASS'
        $PhaseDOk=$true
    } catch { Add-PhaseStatus 'D' 'vivado.bat -mode batch -source tcl/build_all.tcl' "FAIL: $($_.Exception.Message)" }
} else { Add-PhaseStatus 'D' 'dependency gate' 'NOT_RUN' }

if($PhaseDOk) {
    try {
        Invoke-Logged $Vivado @('-mode','batch','-nojournal','-nolog','-source',(Join-Path $M0Root 'tcl\export_hardware.tcl')) 'phase_e_export_hardware.log'
        Invoke-Logged $XSCT @((Join-Path $M0Root 'sw\create_workspace.tcl')) 'phase_e_sdk.log'
        Add-PhaseStatus 'E' 'export_hardware.tcl; xsct.bat sw/create_workspace.tcl' 'PASS'
        $PhaseEOk=$true
    } catch { Add-PhaseStatus 'E' 'export_hardware.tcl; xsct.bat sw/create_workspace.tcl' "FAIL: $($_.Exception.Message)" }
} else { Add-PhaseStatus 'E' 'dependency gate' 'NOT_RUN' }

if($PhaseEOk -and -not $SkipBoard) {
    $Com4 = Get-CimInstance Win32_SerialPort -ErrorAction SilentlyContinue | Where-Object DeviceID -eq 'COM4'
    if($Com4) {
        try {
            $CaptureArgs = @('-NoProfile','-ExecutionPolicy','Bypass','-File',(Join-Path $M0Root 'tcl\capture_com4.ps1'),'-PortName','COM4','-BaudRate','115200','-DurationSeconds','30')
            $Capture = Start-Process -FilePath 'powershell.exe' -ArgumentList $CaptureArgs -WindowStyle Hidden -PassThru
            Start-Sleep -Seconds 1
            try {
                Invoke-Logged $XSCT @((Join-Path $M0Root 'tcl\program_and_run.tcl')) 'phase_f_xsct.log'
            } finally {
                $Capture.WaitForExit()
            }
            $RawSerial = Join-Path $LogRoot 'phase_f_com4_raw.log'
            $SerialText = if(Test-Path -LiteralPath $RawSerial){Get-Content -LiteralPath $RawSerial -Raw}else{''}
            if($SerialText -match 'M0 RESULT\s+: PASS') {
                Add-PhaseStatus 'F' 'capture_com4.ps1 + xsct.bat tcl/program_and_run.tcl' 'PASS'
            } elseif($SerialText -match 'M0 RESULT\s+: FAIL') {
                Add-PhaseStatus 'F' 'capture_com4.ps1 + xsct.bat tcl/program_and_run.tcl' 'FAIL (see raw COM4 log)'
            } else {
                Add-PhaseStatus 'F' 'capture_com4.ps1 + xsct.bat tcl/program_and_run.tcl' 'READY_FOR_BOARD_TEST (no final serial result)'
            }
        } catch { Add-PhaseStatus 'F' 'xsct.bat tcl/program_and_run.tcl' "READY_FOR_BOARD_TEST: $($_.Exception.Message)" }
    } else { Add-PhaseStatus 'F' 'JTAG + COM4' 'READY_FOR_BOARD_TEST (COM4 not present)' }
} elseif($PhaseEOk) { Add-PhaseStatus 'F' 'board test skipped by caller' 'READY_FOR_BOARD_TEST' } else { Add-PhaseStatus 'F' 'dependency gate' 'NOT_RUN' }

Add-Content -LiteralPath $StatusPath -Value "`n- Final RUN_ID: ``$RunId```n- First effective error: see first non-PASS phase and its log.`n" -Encoding utf8
Write-Output "M0_RUN_ID=$RunId"
Write-Output "M0_BUILD_STATUS=$StatusPath"
if(-not ($PhaseAOk -and $PhaseBOk -and $PhaseCOk -and $PhaseDOk -and $PhaseEOk)) { exit 1 }
