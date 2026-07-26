param(
    [string[]]$Cases = @(
        'TC17_ALL_PATTERN_SWITCHES',
        'TC18_FIXED_CODE',
        'TC19_COUNTER',
        'TC20_IMPULSE',
        'TC21_PRBS31',
        'TC46_PRBS31_KNOWN_ANSWER'
    )
)

$ErrorActionPreference = 'Stop'
$M1Root = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$RepoRoot = [System.IO.Path]::GetFullPath((Join-Path $M1Root '..\..'))
$Vivado = 'E:\vivado\Vivado\2019.1\bin\vivado.bat'
$RequiredCases = @(
    'TC17_ALL_PATTERN_SWITCHES',
    'TC18_FIXED_CODE',
    'TC19_COUNTER',
    'TC20_IMPULSE',
    'TC21_PRBS31',
    'TC46_PRBS31_KNOWN_ANSWER'
)

Set-Location $RepoRoot
$GitTopLevel = [System.IO.Path]::GetFullPath((git rev-parse --show-toplevel).Trim())
if (-not $GitTopLevel.Equals($RepoRoot,[System.StringComparison]::OrdinalIgnoreCase)) {
    throw "Wrong Git repository root '$GitTopLevel'; expected '$RepoRoot'"
}
if (-not (Test-Path -LiteralPath $Vivado -PathType Leaf)) {
    throw "Vivado 2019.1 is missing: $Vivado"
}

foreach ($Case in $Cases) {
    if ($RequiredCases -notcontains $Case) {
        throw "Unknown or non-M1-A case: $Case"
    }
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
    if (Test-Path -LiteralPath $Dir) {
        throw "RUN_ID collision before initialization: $Dir"
    }
    New-Item -ItemType Directory -Path $Dir | Out-Null
}
New-Item -ItemType File -Path (Join-Path $RunRoot '.m1_generated_directory') | Out-Null
New-Item -ItemType File -Path (Join-Path $LogRoot '.m1_generated_directory') | Out-Null

$env:M1_RUN_ID = $RunId
$Branch = (git branch --show-current).Trim()
$CommitSha = (git rev-parse HEAD).Trim()
$GitStatus = (git status --short --untracked-files=all | Out-String).TrimEnd()
$VivadoVersion = (& $Vivado -version 2>&1 | Select-Object -First 1)

$Context = @"
M1_RUN_ID=$RunId
GIT_BRANCH=$Branch
GIT_COMMIT=$CommitSha
GIT_STATUS=$($GitStatus -replace "`r?`n", '; ')
VIVADO_VERSION=$VivadoVersion
COMMAND=powershell -NoProfile -ExecutionPolicy Bypass -File work\01_m1_axis_source\tcl\run_m1a.ps1
"@
[System.IO.File]::WriteAllText(
    (Join-Path $LogRoot 'run_context.txt'),
    $Context + [Environment]::NewLine,
    [System.Text.UTF8Encoding]::new($false))

foreach ($Case in $Cases) {
    $env:M1_SIM_CASE = $Case
    $LogPath = Join-Path $LogRoot "$Case.log"
    & $Vivado '-mode' 'batch' '-nojournal' '-nolog' '-source' (Join-Path $M1Root 'sim\run_m1a_sim.tcl') 2>&1 |
        Tee-Object -FilePath $LogPath
    if ($LASTEXITCODE -ne 0) {
        throw "M1-A case failed with exit code $LASTEXITCODE; case=$Case log=$LogPath"
    }
    $LogText = Get-Content -LiteralPath $LogPath -Raw
    if ($LogText -notmatch [regex]::Escape("${Case}_PASS")) {
        throw "M1-A case is missing its machine PASS marker; case=$Case log=$LogPath"
    }
}
Remove-Item Env:M1_SIM_CASE -ErrorAction SilentlyContinue

$MissingCases = @($RequiredCases | Where-Object { $Cases -notcontains $_ })
if ($MissingCases.Count -ne 0) {
    throw "M1-A aggregate requires every mandatory case; missing=$($MissingCases -join ',')"
}

$AggregateLog = Join-Path $LogRoot 'M1_A_AGGREGATE.log'
$AggregateLines = [System.Collections.Generic.List[string]]::new()
$AggregateLines.Add("M1_RUN_ID=$RunId")
foreach ($Case in $RequiredCases) {
    $CaseLog = Join-Path $LogRoot "$Case.log"
    if (-not (Test-Path -LiteralPath $CaseLog -PathType Leaf)) {
        throw "Missing required raw log: $CaseLog"
    }
    $CaseHash = (Get-FileHash -LiteralPath $CaseLog -Algorithm SHA256).Hash
    $AggregateLines.Add("CASE=$Case RESULT=PASS LOG=$CaseLog SHA256=$CaseHash")
}
$AggregateLines.Add('M1_TEST_PATTERN_PASS')
$AggregateLines.Add('M1_A_ALL_PASS')
[System.IO.File]::WriteAllLines($AggregateLog,$AggregateLines,[System.Text.UTF8Encoding]::new($false))

$EvidencePath = Join-Path $M1Root "reports\evidence\M1_${RunId}_M1A_PASS.txt"
$EvidenceLines = [System.Collections.Generic.List[string]]::new()
$EvidenceLines.Add('M1-A MACHINE EVIDENCE')
$EvidenceLines.Add("RUN_ID=$RunId")
$EvidenceLines.Add("GIT_BRANCH=$Branch")
$EvidenceLines.Add("GIT_COMMIT=$CommitSha")
$EvidenceLines.Add("VIVADO_VERSION=$VivadoVersion")
$EvidenceLines.Add("RAW_LOG_ROOT=$LogRoot")
$EvidenceLines.Add("AGGREGATE_LOG=$AggregateLog")
$EvidenceLines.Add("AGGREGATE_SHA256=$((Get-FileHash -LiteralPath $AggregateLog -Algorithm SHA256).Hash)")
foreach ($Line in $AggregateLines) {
    $EvidenceLines.Add($Line)
}
[System.IO.File]::WriteAllLines($EvidencePath,$EvidenceLines,[System.Text.UTF8Encoding]::new($false))

Write-Output "M1_RUN_ID=$RunId"
Write-Output "M1_RAW_LOG_ROOT=$LogRoot"
Write-Output "M1_EVIDENCE=$EvidencePath"
Write-Output 'M1_TEST_PATTERN_PASS'
Write-Output 'M1_A_ALL_PASS'
