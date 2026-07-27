param(
    [ValidateSet('A','B','C','D','E','F','G','H')][string]$Through = 'B',
    [switch]$Final
)

$ErrorActionPreference='Stop'
$M2Root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$RepoRoot=[IO.Path]::GetFullPath((Join-Path $M2Root '..\..'))
Set-Location $RepoRoot
$top=[IO.Path]::GetFullPath((git rev-parse --show-toplevel).Trim())
if(-not $top.Equals($RepoRoot,[StringComparison]::OrdinalIgnoreCase)){throw "Wrong repository $top"}
if((git branch --show-current).Trim() -ne 'feat/m2-dma-ddr'){throw 'M2 must run on feat/m2-dma-ddr'}
$head=(git rev-parse HEAD).Trim(); $m1=(git rev-parse feat/m1-axis-source).Trim()
if((git merge-base HEAD feat/m1-axis-source).Trim() -ne $m1){throw 'M1 baseline is not contained in HEAD'}
$kind=if($Final){'FINAL'}else{'DEV'}
$stamp=Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$nonce=[Guid]::NewGuid().ToString('N').Substring(0,8)
$runId="m2_$($kind.ToLower())_${stamp}_$nonce"
$buildRoot=Join-Path $M2Root "build\runs\$runId"
$sdkRoot=Join-Path $M2Root "sdk_workspace\runs\$runId"
$logRoot=Join-Path $M2Root "reports\logs\generated\$runId"
foreach($d in @($buildRoot,$sdkRoot,$logRoot)){
    if(Test-Path -LiteralPath $d){throw "RUN_ID collision $d"}
    New-Item -ItemType Directory -Path $d | Out-Null
    New-Item -ItemType File -Path (Join-Path $d '.m2_generated_directory') | Out-Null
}
$env:M2_RUN_ID=$runId; $env:M2_RUN_KIND=$kind
$env:M2_BUILD_ROOT=$buildRoot; $env:M2_SDK_ROOT=$sdkRoot; $env:M2_LOG_ROOT=$logRoot
$env:M2_BASE_COMMIT=$head; $env:M1_BASE_COMMIT=$m1

function Get-ManifestFiles {
    $items=[Collections.Generic.List[string]]::new()
    $items.Add((Join-Path $RepoRoot '.gitignore'))
    foreach($dir in @('config','rtl','sim','ip_src','tcl','sw','constraints')){
        $p=Join-Path $M2Root $dir
        if(Test-Path -LiteralPath $p){Get-ChildItem -LiteralPath $p -Recurse -File | ForEach-Object {$items.Add($_.FullName)}}
    }
    Get-ChildItem -LiteralPath (Join-Path $RepoRoot 'work\01_m1_axis_source\rtl') -Filter '*.sv' -File | ForEach-Object {$items.Add($_.FullName)}
    $items | Sort-Object -Unique
}
function Write-Manifest([string]$label){
    $manifest=Join-Path $logRoot "${label}_source_manifest.txt"
    $lines=foreach($f in Get-ManifestFiles){
        $full=[IO.Path]::GetFullPath($f)
        $prefix=$RepoRoot.TrimEnd([IO.Path]::DirectorySeparatorChar)+[IO.Path]::DirectorySeparatorChar
        if(-not $full.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)){throw "Manifest input outside repository: $full"}
        $rel=$full.Substring($prefix.Length).Replace('\','/')
        $size=(Get-Item -LiteralPath $f).Length
        $sha=(Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash
        "$rel`t$size`t$sha"
    }
    [IO.File]::WriteAllLines($manifest,$lines,[Text.UTF8Encoding]::new($false))
    $hash=(Get-FileHash -LiteralPath $manifest -Algorithm SHA256).Hash
    Set-Content -LiteralPath (Join-Path $logRoot "${label}_source_manifest_sha256.txt") -Value $hash -Encoding ascii
    return $hash
}

git status --short --untracked-files=all | Set-Content -LiteralPath (Join-Path $logRoot 'git_status_snapshot.txt') -Encoding utf8
$diffPath=Join-Path $logRoot 'frozen_tracked_diff.patch'
git diff -- .gitignore work/02_m2_dma_ddr/config work/02_m2_dma_ddr/rtl work/02_m2_dma_ddr/sim work/02_m2_dma_ddr/ip_src work/02_m2_dma_ddr/tcl work/02_m2_dma_ddr/sw work/02_m2_dma_ddr/constraints | Set-Content -LiteralPath $diffPath -Encoding utf8
$diffHash=(Get-FileHash -LiteralPath $diffPath -Algorithm SHA256).Hash
Set-Content -LiteralPath (Join-Path $logRoot 'frozen_tracked_diff_sha256.txt') -Value $diffHash -Encoding ascii
$startHash=Write-Manifest 'start'
$context=@(
    "RUN_ID=$runId","RUN_KIND=$kind","BRANCH=$((git branch --show-current).Trim())","HEAD=$head",
    "M2_BASE_COMMIT=$head","M1_BASE_COMMIT=$m1","SOURCE_MANIFEST_SHA256=$startHash",
    "FROZEN_TRACKED_DIFF_SHA256=$diffHash","BUILD_ROOT=$buildRoot","SDK_ROOT=$sdkRoot","LOG_ROOT=$logRoot")
Set-Content -LiteralPath (Join-Path $logRoot 'run_context.txt') -Value $context -Encoding utf8

$contractFiles=Get-ChildItem -LiteralPath (Join-Path $M2Root 'config') -Filter 'M2_*.md' -File
if($contractFiles.Count -ne 6 -or ($contractFiles | Where-Object Length -eq 0)){throw 'M2-A contract set incomplete'}
if(git diff --name-only -- work/00_m0_base work/01_m1_axis_source){throw 'M0/M1 modified'}
Set-Content -LiteralPath (Join-Path $logRoot 'M2A_CONTRACT_PASS.txt') -Value 'M2A_CONTRACT_PASS' -Encoding ascii
if($Through -eq 'A'){Write-Output "M2_RUN_ID=$runId"; exit 0}

& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'run_m2b.ps1')
if($LASTEXITCODE -ne 0){exit $LASTEXITCODE}
if($Through -eq 'B'){Write-Output "M2_RUN_ID=$runId"; Write-Output "M2_RUN_KIND=$kind"; Write-Output "M2_SOURCE_MANIFEST_SHA256=$startHash"; exit 0}

& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'run_m2c.ps1')
if($LASTEXITCODE -ne 0){exit $LASTEXITCODE}
if($Through -eq 'C'){Write-Output "M2_RUN_ID=$runId"; Write-Output "M2_RUN_KIND=$kind"; Write-Output "M2_SOURCE_MANIFEST_SHA256=$startHash"; exit 0}

& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'run_m2d.ps1')
if($LASTEXITCODE -ne 0){exit $LASTEXITCODE}
if($Through -eq 'D'){Write-Output "M2_RUN_ID=$runId"; Write-Output "M2_RUN_KIND=$kind"; Write-Output "M2_SOURCE_MANIFEST_SHA256=$startHash"; exit 0}

& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'run_m2board.ps1')
if($LASTEXITCODE -ne 0){exit $LASTEXITCODE}
if($Through -ne 'H'){Write-Output "M2_RUN_ID=$runId"; Write-Output "M2_RUN_KIND=$kind"; Write-Output "M2_SOURCE_MANIFEST_SHA256=$startHash"; exit 0}

if(-not$Final){
    Set-Content -LiteralPath (Join-Path $logRoot 'M2H_FINAL_NOT_RUN.txt') -Value 'M2H_FINAL_NOT_RUN: invoke run_m2.ps1 -Through H -Final after DEV board qualification' -Encoding ascii
    Write-Output 'M2H_FINAL_NOT_RUN'; Write-Output "M2_RUN_ID=$runId"; exit 0
}
$endHash=Write-Manifest 'end'
$startManifest=Get-Content -LiteralPath (Join-Path $logRoot 'start_source_manifest.txt')
$endManifest=Get-Content -LiteralPath (Join-Path $logRoot 'end_source_manifest.txt')
if($startHash-ne$endHash-or(Compare-Object $startManifest $endManifest)){throw 'FINAL source manifest changed during run'}
Set-Content -LiteralPath (Join-Path $logRoot 'M2H_SOURCE_MANIFEST_MATCH_PASS.txt') -Value "M2H_SOURCE_MANIFEST_MATCH_PASS SHA256=$startHash" -Encoding ascii
$evidenceRoot=Join-Path $M2Root 'reports\evidence';New-Item -ItemType Directory -Path $evidenceRoot -Force|Out-Null
if(Test-Path -LiteralPath (Join-Path $logRoot 'M2_BOARD_PASS.txt')){
    $result='M2_ALL_PASS';$evidence=Join-Path $evidenceRoot "M2_${runId}_PASS.txt"
    Set-Content -LiteralPath (Join-Path $logRoot 'M2_ALL_PASS.txt') -Value 'M2_ALL_PASS' -Encoding ascii
}else{$result='M2_PARTIAL';$evidence=Join-Path $evidenceRoot "M2_${runId}_PARTIAL.txt"}
$ev=@("RESULT=$result","RUN_ID=$runId","RUN_KIND=FINAL","SOURCE_MANIFEST_SHA256=$startHash","HEAD=$head","M1_BASE_COMMIT=$m1","M2 sources are uncommitted.","UART_SHA256=$((Get-FileHash (Join-Path $logRoot 'M2_BOARD_UART_raw.log') -Algorithm SHA256).Hash)")
Set-Content -LiteralPath $evidence -Value $ev -Encoding utf8
Write-Output $result

Write-Output "M2_RUN_ID=$runId"
Write-Output "M2_RUN_KIND=$kind"
Write-Output "M2_SOURCE_MANIFEST_SHA256=$startHash"
