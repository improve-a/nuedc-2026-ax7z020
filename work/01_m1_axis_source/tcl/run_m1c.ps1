$ErrorActionPreference = 'Stop'
$M1Root = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$RepoRoot = [System.IO.Path]::GetFullPath((Join-Path $M1Root '..\..'))
$Vivado = 'E:\vivado\Vivado\2019.1\bin\vivado.bat'
$FrozenBranch = 'feat/m1-axis-source'
$FrozenHead = 'f4bdb46721b2ddae6bc024b777251f3c61b88bfb'

$M1ACases = @('TC17_ALL_PATTERN_SWITCHES','TC18_FIXED_CODE','TC19_COUNTER','TC20_IMPULSE','TC21_PRBS31','TC46_PRBS31_KNOWN_ANSWER')
$M1BCases = @(
    'M1B_TC01_ALWAYS_READY_COUNTER','M1B_TC02_ALWAYS_READY_PRBS','M1B_TC03_PERIODIC_BACKPRESSURE',
    'M1B_TC04_RANDOM_BACKPRESSURE_FIXED_SEED','M1B_TC05_RANDOM_BACKPRESSURE_SECOND_SEED',
    'M1B_TC06_LONG_STALL_STABILITY','M1B_TC07_BACK_TO_BACK_THROUGHPUT','M1B_TC08_RESET_WHILE_STREAMING',
    'M1B_TC09_RESET_WHILE_STALLED','M1B_TC10_MIDCYCLE_READY_TOGGLE','M1B_TC11_FIXED_CODE_BACKPRESSURE',
    'M1B_TC12_IMPULSE_BACKPRESSURE','M1B_TC13_START_WHILE_RUNNING_IGNORED',
    'M1B_TC14_RUNTIME_CONFIG_CHANGE_IGNORED','M1B_TC15_READY_HIGH_DURING_START_NO_EARLY_TRANSFER'
)
$M1CCases = @(
    'M1C_TC01_LEN1_SINGLE','M1C_TC02_LEN2_SINGLE_PRBS','M1C_TC03_MAX4096_SINGLE',
    'M1C_TC04_CONT_COUNTER_NO_BUBBLE','M1C_TC05_CONT_PRBS_PERIODIC_BP','M1C_TC06_CONT_IMPULSE_RESET',
    'M1C_TC07_FIXED_RANDOM_BP','M1C_TC08_STALLED_TAIL','M1C_TC09_RESET_MID_PACKET',
    'M1C_TC10_RESET_STALLED_TAIL'
)
$Seeds = @{
    'M1B_TC04_RANDOM_BACKPRESSURE_FIXED_SEED'='55AA1234';
    'M1B_TC05_RANDOM_BACKPRESSURE_SECOND_SEED'='DEADBEEF';
    'M1B_TC12_IMPULSE_BACKPRESSURE'='13579BDF';
    'M1C_TC07_FIXED_RANDOM_BP'='6D2B79F5'
}
$CExpected = @{
    'M1C_TC01_LEN1_SINGLE'=@(1,1); 'M1C_TC02_LEN2_SINGLE_PRBS'=@(2,1);
    'M1C_TC03_MAX4096_SINGLE'=@(4096,1); 'M1C_TC04_CONT_COUNTER_NO_BUBBLE'=@(16,4);
    'M1C_TC05_CONT_PRBS_PERIODIC_BP'=@(15,3); 'M1C_TC06_CONT_IMPULSE_RESET'=@(12,3);
    'M1C_TC07_FIXED_RANDOM_BP'=@(7,1); 'M1C_TC08_STALLED_TAIL'=@(8,2);
    'M1C_TC09_RESET_MID_PACKET'=@(11,1); 'M1C_TC10_RESET_STALLED_TAIL'=@(3,1)
}

Set-Location $RepoRoot
function Assert-Gate([string]$Stage) {
    $Branch = (git branch --show-current).Trim()
    $Head = (git rev-parse HEAD).Trim()
    if ($Branch -ne $FrozenBranch -or $Head -ne $FrozenHead) { throw "$Stage frozen Git identity failed branch=$Branch head=$Head" }
    git diff --check
    if ($LASTEXITCODE -ne 0) { throw "$Stage git diff --check failed" }
    $Status = @(git status --short --untracked-files=all)
    foreach ($Line in $Status) {
        $Path = $Line.Substring(3)
        if ($Path -ne '.gitignore' -and $Path -notmatch '^work[\\/]01_m1_axis_source([\\/]|$)') {
            throw "$Stage whitelist violation: $Line"
        }
    }
    return ($Status -join '; ')
}

$InitialStatus = Assert-Gate 'M1-C start'
if (-not (Test-Path -LiteralPath $Vivado -PathType Leaf)) { throw "Vivado missing: $Vivado" }
$RunId = 'm1_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '_' + ([guid]::NewGuid().ToString('N').Substring(0,8))
$RunRoot = Join-Path $M1Root "build\runs\$RunId"
$LogRoot = Join-Path $M1Root "reports\logs\generated\$RunId"
foreach ($Dir in @($RunRoot,$LogRoot)) {
    if (Test-Path -LiteralPath $Dir) { throw "RUN_ID collision: $Dir" }
    New-Item -ItemType Directory -Path $Dir | Out-Null
    New-Item -ItemType File -Path (Join-Path $Dir '.m1_generated_directory') | Out-Null
}
$env:M1_RUN_ID = $RunId
$VivadoVersion = (& $Vivado -version 2>&1 | Select-Object -First 1)
$CommandText = 'powershell -NoProfile -ExecutionPolicy Bypass -File work\01_m1_axis_source\tcl\run_m1c.ps1'

function Invoke-Case([string]$Case,[string]$Seed,[string]$Tcl,[string]$Sentinel,[string]$Marker) {
    $env:M1_SIM_CASE = $Case; $env:M1_SEED = $Seed
    $Log = Join-Path $LogRoot "$Case.log"
    & $Vivado '-mode' 'batch' '-nojournal' '-nolog' '-source' $Tcl 2>&1 | Tee-Object -FilePath $Log | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "case failed exit=$LASTEXITCODE case=$Case log=$Log" }
    $Text = Get-Content -LiteralPath $Log -Raw
    if ($Text -notmatch [regex]::Escape($Marker)) { throw "marker missing case=$Case marker=$Marker log=$Log" }
    $EscapedCase = [regex]::Escape($Case)
    $SentinelPattern = '[\\/](?:' + $EscapedCase + '|[abc][0-9][0-9])[\\/]'
    $Found = Get-ChildItem -LiteralPath $RunRoot -Recurse -Filter $Sentinel |
        Where-Object {$_.FullName -match $SentinelPattern}
    if (-not $Found) { throw "sentinel missing case=$Case" }
    Write-Host "CASE_PASS phase=$($Case.Substring(0,3)) case=$Case"
    return $Log
}

$Logs = [ordered]@{}
foreach ($Case in $M1ACases) {
    $Logs[$Case] = Invoke-Case $Case '00000000' (Join-Path $M1Root 'sim\run_m1a_sim.tcl') 'm1_test.pass' "${Case}_PASS"
}
foreach ($Case in $M1BCases) {
    $Seed = if ($Seeds.ContainsKey($Case)) {$Seeds[$Case]} else {'00000000'}
    $Logs[$Case] = Invoke-Case $Case $Seed (Join-Path $M1Root 'sim\run_m1b_sim.tcl') 'm1b_test.pass' "${Case}_PASS"
}
$CResults = [ordered]@{}
foreach ($Case in $M1CCases) {
    $Seed = if ($Seeds.ContainsKey($Case)) {$Seeds[$Case]} else {'00000000'}
    $Log = Invoke-Case $Case $Seed (Join-Path $M1Root 'sim\run_m1c_sim.tcl') 'm1c_test.pass' "${Case}_PASS"
    $Logs[$Case] = $Log
    $Text = Get-Content -LiteralPath $Log -Raw
    $Match = [regex]::Match($Text,'M1C_CASE_STATS case='+[regex]::Escape($Case)+' seed=([0-9A-Fa-f]{8}) fires=([0-9]+) packets=([0-9]+) stalls=([0-9]+) ready_signature=([0-9A-Fa-f]{8})')
    if (-not $Match.Success) { throw "stats missing case=$Case" }
    $Expected = $CExpected[$Case]
    if ([int]$Match.Groups[2].Value -ne $Expected[0] -or [int]$Match.Groups[3].Value -ne $Expected[1]) { throw "stats mismatch case=$Case" }
    $CResults[$Case] = [pscustomobject]@{Seed=$Match.Groups[1].Value.ToUpperInvariant();Fires=[int]$Match.Groups[2].Value;Packets=[int]$Match.Groups[3].Value;Stalls=[int]$Match.Groups[4].Value;Signature=$Match.Groups[5].Value.ToUpperInvariant()}
}

$FinalStatus = Assert-Gate 'M1-C final'
$Aggregate = Join-Path $LogRoot 'M1_C_AGGREGATE.log'
$Lines = [System.Collections.Generic.List[string]]::new()
$Lines.Add("M1_RUN_ID=$RunId"); $Lines.Add('M1_WHITELIST_AUDIT=PASS')
foreach ($Case in $M1ACases) { $Lines.Add("PHASE=M1A CASE=$Case RESULT=PASS LOG=$($Logs[$Case]) SHA256=$((Get-FileHash $Logs[$Case] -Algorithm SHA256).Hash)") }
$Lines.Add('M1_TEST_PATTERN_PASS'); $Lines.Add('M1_A_ALL_PASS')
foreach ($Case in $M1BCases) { $Lines.Add("PHASE=M1B CASE=$Case RESULT=PASS LOG=$($Logs[$Case]) SHA256=$((Get-FileHash $Logs[$Case] -Algorithm SHA256).Hash)") }
$Lines.Add('M1_BACKPRESSURE_PASS'); $Lines.Add('M1_B_ALL_PASS')
foreach ($Case in $M1CCases) { $R=$CResults[$Case]; $Lines.Add("PHASE=M1C CASE=$Case RESULT=PASS SEED=$($R.Seed) FIRES=$($R.Fires) PACKETS=$($R.Packets) STALLS=$($R.Stalls) READY_SIGNATURE=$($R.Signature) LOG=$($Logs[$Case]) SHA256=$((Get-FileHash $Logs[$Case] -Algorithm SHA256).Hash)") }
$Lines.Add('M1_PACKETIZER_PASS'); $Lines.Add('M1_C_ALL_PASS')
[System.IO.File]::WriteAllLines($Aggregate,$Lines,[System.Text.UTF8Encoding]::new($false))

$Evidence = Join-Path $M1Root "reports\evidence\M1_${RunId}_M1C_PASS.txt"
$EvidenceLines = [System.Collections.Generic.List[string]]::new()
foreach ($Line in @('M1-C MACHINE EVIDENCE',"RUN_ID=$RunId","GIT_BRANCH=$FrozenBranch","GIT_HEAD=$FrozenHead",'HEAD_FROZEN_MATCH=YES',"GIT_STATUS_START=$InitialStatus","GIT_STATUS_FINAL=$FinalStatus",'GIT_DIFF_CHECK=PASS','MODIFICATION_WHITELIST=PASS',"VIVADO_VERSION=$VivadoVersion",'TARGET_PART=xc7z020clg400-2',"COMMAND=$CommandText","RAW_LOG_ROOT=$LogRoot","AGGREGATE_LOG=$Aggregate")) {$EvidenceLines.Add($Line)}
$EvidenceLines.Add("AGGREGATE_SHA256=$((Get-FileHash $Aggregate -Algorithm SHA256).Hash)")
foreach ($Line in $Lines) {$EvidenceLines.Add($Line)}
[System.IO.File]::WriteAllLines($Evidence,$EvidenceLines,[System.Text.UTF8Encoding]::new($false))
Write-Output "M1_RUN_ID=$RunId"
Write-Output "M1_EVIDENCE=$Evidence"
Write-Output 'M1_PACKETIZER_PASS'
Write-Output 'M1_C_ALL_PASS'
