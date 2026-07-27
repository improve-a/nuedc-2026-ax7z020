$ErrorActionPreference = 'Stop'
$M1Root = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$RepoRoot = [System.IO.Path]::GetFullPath((Join-Path $M1Root '..\..'))
$Vivado = 'E:\vivado\Vivado\2019.1\bin\vivado.bat'

$M1ACases = @(
    'TC17_ALL_PATTERN_SWITCHES',
    'TC18_FIXED_CODE',
    'TC19_COUNTER',
    'TC20_IMPULSE',
    'TC21_PRBS31',
    'TC46_PRBS31_KNOWN_ANSWER'
)

$M1BCases = @(
    'M1B_TC01_ALWAYS_READY_COUNTER',
    'M1B_TC02_ALWAYS_READY_PRBS',
    'M1B_TC03_PERIODIC_BACKPRESSURE',
    'M1B_TC04_RANDOM_BACKPRESSURE_FIXED_SEED',
    'M1B_TC05_RANDOM_BACKPRESSURE_SECOND_SEED',
    'M1B_TC06_LONG_STALL_STABILITY',
    'M1B_TC07_BACK_TO_BACK_THROUGHPUT',
    'M1B_TC08_RESET_WHILE_STREAMING',
    'M1B_TC09_RESET_WHILE_STALLED',
    'M1B_TC10_MIDCYCLE_READY_TOGGLE',
    'M1B_TC11_FIXED_CODE_BACKPRESSURE',
    'M1B_TC12_IMPULSE_BACKPRESSURE',
    'M1B_TC13_START_WHILE_RUNNING_IGNORED',
    'M1B_TC14_RUNTIME_CONFIG_CHANGE_IGNORED',
    'M1B_TC15_READY_HIGH_DURING_START_NO_EARLY_TRANSFER'
)

$Seeds = @{
    'M1B_TC01_ALWAYS_READY_COUNTER' = '00000000'
    'M1B_TC02_ALWAYS_READY_PRBS' = '00000000'
    'M1B_TC03_PERIODIC_BACKPRESSURE' = '00000000'
    'M1B_TC04_RANDOM_BACKPRESSURE_FIXED_SEED' = '55AA1234'
    'M1B_TC05_RANDOM_BACKPRESSURE_SECOND_SEED' = 'DEADBEEF'
    'M1B_TC06_LONG_STALL_STABILITY' = '00000000'
    'M1B_TC07_BACK_TO_BACK_THROUGHPUT' = '00000000'
    'M1B_TC08_RESET_WHILE_STREAMING' = '00000000'
    'M1B_TC09_RESET_WHILE_STALLED' = '00000000'
    'M1B_TC10_MIDCYCLE_READY_TOGGLE' = '00000000'
    'M1B_TC11_FIXED_CODE_BACKPRESSURE' = '00000000'
    'M1B_TC12_IMPULSE_BACKPRESSURE' = '13579BDF'
    'M1B_TC13_START_WHILE_RUNNING_IGNORED' = '00000000'
    'M1B_TC14_RUNTIME_CONFIG_CHANGE_IGNORED' = '00000000'
    'M1B_TC15_READY_HIGH_DURING_START_NO_EARLY_TRANSFER' = '00000000'
}

$Targets = @{
    'M1B_TC01_ALWAYS_READY_COUNTER' = 16
    'M1B_TC02_ALWAYS_READY_PRBS' = 16
    'M1B_TC03_PERIODIC_BACKPRESSURE' = 24
    'M1B_TC04_RANDOM_BACKPRESSURE_FIXED_SEED' = 128
    'M1B_TC05_RANDOM_BACKPRESSURE_SECOND_SEED' = 64
    'M1B_TC06_LONG_STALL_STABILITY' = 8
    'M1B_TC07_BACK_TO_BACK_THROUGHPUT' = 32
    'M1B_TC08_RESET_WHILE_STREAMING' = 12
    'M1B_TC09_RESET_WHILE_STALLED' = 10
    'M1B_TC10_MIDCYCLE_READY_TOGGLE' = 8
    'M1B_TC11_FIXED_CODE_BACKPRESSURE' = 16
    'M1B_TC12_IMPULSE_BACKPRESSURE' = 16
    'M1B_TC13_START_WHILE_RUNNING_IGNORED' = 32
    'M1B_TC14_RUNTIME_CONFIG_CHANGE_IGNORED' = 32
    'M1B_TC15_READY_HIGH_DURING_START_NO_EARLY_TRANSFER' = 8
}

Set-Location $RepoRoot
$GitTopLevel = [System.IO.Path]::GetFullPath((git rev-parse --show-toplevel).Trim())
if (-not $GitTopLevel.Equals($RepoRoot,[System.StringComparison]::OrdinalIgnoreCase)) {
    throw "Wrong Git repository root '$GitTopLevel'; expected '$RepoRoot'"
}
if (-not (Test-Path -LiteralPath $Vivado -PathType Leaf)) {
    throw "Vivado 2019.1 is missing: $Vivado"
}

$RunId = 'm1_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '_' + ([guid]::NewGuid().ToString('N').Substring(0,8))
$RunRoot = Join-Path $M1Root "build\runs\$RunId"
$LogRoot = Join-Path $M1Root "reports\logs\generated\$RunId"

function Assert-SafeM1Path([string]$Path,[string]$Label) {
    $FullPath = [System.IO.Path]::GetFullPath($Path)
    $SafePrefix = $M1Root.TrimEnd([System.IO.Path]::DirectorySeparatorChar) + [System.IO.Path]::DirectorySeparatorChar
    if (-not $FullPath.StartsWith($SafePrefix,[System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Unsafe $Label path outside M1 root: $FullPath"
    }
}

Assert-SafeM1Path $RunRoot 'run'
Assert-SafeM1Path $LogRoot 'log'
foreach ($Dir in @($RunRoot,$LogRoot)) {
    if (Test-Path -LiteralPath $Dir) { throw "RUN_ID collision: $Dir" }
    New-Item -ItemType Directory -Path $Dir | Out-Null
    New-Item -ItemType File -Path (Join-Path $Dir '.m1_generated_directory') | Out-Null
}

$env:M1_RUN_ID = $RunId
$Branch = (git branch --show-current).Trim()
$CommitSha = (git rev-parse HEAD).Trim()
$GitStatus = (git status --short --untracked-files=all | Out-String).TrimEnd()
$VivadoVersion = (& $Vivado -version 2>&1 | Select-Object -First 1)
$CommandText = 'powershell -NoProfile -ExecutionPolicy Bypass -File work\01_m1_axis_source\tcl\run_m1b.ps1'

$Context = @"
M1_RUN_ID=$RunId
GIT_BRANCH=$Branch
GIT_COMMIT=$CommitSha
GIT_STATUS=$($GitStatus -replace "`r?`n", '; ')
VIVADO_VERSION=$VivadoVersion
COMMAND=$CommandText
M1A_REGRESSION_TRIGGERED=YES
M1A_REGRESSION_REASON=m1_pattern_engine.sv changed to add next_data_o
"@
[System.IO.File]::WriteAllText((Join-Path $LogRoot 'run_context.txt'),$Context + [Environment]::NewLine,[System.Text.UTF8Encoding]::new($false))

function Invoke-VivadoCase([string]$Case,[string]$Seed,[string]$Tcl,[string]$LogName) {
    $env:M1_SIM_CASE = $Case
    $env:M1_SEED = $Seed
    $LogPath = Join-Path $LogRoot $LogName
    & $Vivado '-mode' 'batch' '-nojournal' '-nolog' '-source' $Tcl 2>&1 |
        Tee-Object -FilePath $LogPath | ForEach-Object { Write-Host $_ }
    if ($LASTEXITCODE -ne 0) {
        throw "Simulation failed with exit code $LASTEXITCODE; case=$Case log=$LogPath"
    }
    return $LogPath
}

$M1ALogPaths = @{}
foreach ($Case in $M1ACases) {
    $LogPath = Invoke-VivadoCase $Case '00000000' (Join-Path $M1Root 'sim\run_m1a_sim.tcl') "M1A_$Case.log"
    $Text = Get-Content -LiteralPath $LogPath -Raw
    if ($Text -notmatch [regex]::Escape("${Case}_PASS")) {
        throw "M1-A regression marker missing; case=$Case log=$LogPath"
    }
    $M1ALogPaths[$Case] = $LogPath
}

$M1BResults = @{}
foreach ($Case in $M1BCases) {
    $Seed = $Seeds[$Case]
    $LogPath = Invoke-VivadoCase $Case $Seed (Join-Path $M1Root 'sim\run_m1b_sim.tcl') "$Case.log"
    $Text = Get-Content -LiteralPath $LogPath -Raw
    if ($Text -notmatch [regex]::Escape("${Case}_PASS")) {
        throw "M1-B marker missing; case=$Case log=$LogPath"
    }
    $StatsPattern = 'M1B_CASE_STATS case=' + [regex]::Escape($Case) + ' seed=([0-9A-Fa-f]{8}) target=([0-9]+) actual=([0-9]+) stalls=([0-9]+) ready_signature=([0-9A-Fa-f]{8})'
    $Match = [regex]::Match($Text,$StatsPattern)
    if (-not $Match.Success) {
        throw "M1-B stats line missing; case=$Case log=$LogPath"
    }
    $Target = [int]$Match.Groups[2].Value
    $Actual = [int]$Match.Groups[3].Value
    if ($Target -ne $Targets[$Case] -or $Actual -ne $Target) {
        throw "M1-B count mismatch; case=$Case expected=$($Targets[$Case]) logged_target=$Target actual=$Actual"
    }
    $M1BResults[$Case] = [pscustomobject]@{
        Log=$LogPath; Seed=$Match.Groups[1].Value.ToUpperInvariant(); Target=$Target; Actual=$Actual;
        Stalls=[int]$Match.Groups[4].Value; Signature=$Match.Groups[5].Value.ToUpperInvariant()
    }
}

Remove-Item Env:M1_SIM_CASE -ErrorAction SilentlyContinue
Remove-Item Env:M1_SEED -ErrorAction SilentlyContinue

$AggregateLog = Join-Path $LogRoot 'M1_B_AGGREGATE.log'
$AggregateLines = [System.Collections.Generic.List[string]]::new()
$AggregateLines.Add("M1_RUN_ID=$RunId")
$AggregateLines.Add('M1A_REGRESSION_TRIGGERED=YES')
foreach ($Case in $M1ACases) {
    $LogPath = $M1ALogPaths[$Case]
    $Hash = (Get-FileHash -LiteralPath $LogPath -Algorithm SHA256).Hash
    $AggregateLines.Add("PHASE=M1A CASE=$Case RESULT=PASS LOG=$LogPath SHA256=$Hash")
}
$AggregateLines.Add('M1_TEST_PATTERN_PASS')
$AggregateLines.Add('M1_A_ALL_PASS')
foreach ($Case in $M1BCases) {
    $Result = $M1BResults[$Case]
    $Hash = (Get-FileHash -LiteralPath $Result.Log -Algorithm SHA256).Hash
    $AggregateLines.Add("PHASE=M1B CASE=$Case RESULT=PASS SEED=$($Result.Seed) TARGET=$($Result.Target) ACTUAL=$($Result.Actual) STALLS=$($Result.Stalls) READY_SIGNATURE=$($Result.Signature) LOG=$($Result.Log) SHA256=$Hash")
}
$AggregateLines.Add('M1_BACKPRESSURE_PASS')
$AggregateLines.Add('M1_B_ALL_PASS')
[System.IO.File]::WriteAllLines($AggregateLog,$AggregateLines,[System.Text.UTF8Encoding]::new($false))

$EvidencePath = Join-Path $M1Root "reports\evidence\M1_${RunId}_M1B_PASS.txt"
$EvidenceLines = [System.Collections.Generic.List[string]]::new()
$EvidenceLines.Add('M1-B MACHINE EVIDENCE')
$EvidenceLines.Add("RUN_ID=$RunId")
$EvidenceLines.Add("GIT_BRANCH=$Branch")
$EvidenceLines.Add("GIT_COMMIT=$CommitSha")
$EvidenceLines.Add("GIT_STATUS=$($GitStatus -replace "`r?`n", '; ')")
$EvidenceLines.Add("VIVADO_VERSION=$VivadoVersion")
$EvidenceLines.Add("COMMAND=$CommandText")
$EvidenceLines.Add("RAW_LOG_ROOT=$LogRoot")
$EvidenceLines.Add("AGGREGATE_LOG=$AggregateLog")
$EvidenceLines.Add("AGGREGATE_SHA256=$((Get-FileHash -LiteralPath $AggregateLog -Algorithm SHA256).Hash)")
foreach ($Line in $AggregateLines) { $EvidenceLines.Add($Line) }
[System.IO.File]::WriteAllLines($EvidencePath,$EvidenceLines,[System.Text.UTF8Encoding]::new($false))

Write-Output "M1_RUN_ID=$RunId"
Write-Output "M1_RAW_LOG_ROOT=$LogRoot"
Write-Output "M1_EVIDENCE=$EvidencePath"
Write-Output 'M1_A_ALL_PASS'
Write-Output 'M1_BACKPRESSURE_PASS'
Write-Output 'M1_B_ALL_PASS'
