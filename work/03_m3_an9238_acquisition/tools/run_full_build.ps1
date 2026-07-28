param(
    [string]$RepoRoot="",
    [string]$VivadoRoot="E:\vivado\Vivado\2019.1",
    [string]$RunId=""
)
$ErrorActionPreference='Stop'
if([string]::IsNullOrWhiteSpace($RepoRoot)){$RepoRoot=(Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path}
$RepoRoot=(Resolve-Path -LiteralPath $RepoRoot).Path
$m3=Join-Path $RepoRoot 'work\03_m3_an9238_acquisition'
if([string]::IsNullOrWhiteSpace($RunId)){$RunId='dev_m3_full_{0}' -f (Get-Date -Format 'yyyyMMdd_HHmmss_fff')}
$vivado=Join-Path $VivadoRoot 'bin\vivado.bat'
if(-not(Test-Path -LiteralPath $vivado)){throw "Vivado missing $vivado"}
$root=[IO.Path]::GetFullPath((Join-Path $m3 'generated\full'))
$generated=[IO.Path]::GetFullPath((Join-Path $m3 'generated'))
if(-not $root.StartsWith($generated+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw "unsafe full-build root $root"}
if(Test-Path -LiteralPath $root){Remove-Item -LiteralPath $root -Recurse -Force}
New-Item -ItemType Directory -Path $root|Out-Null
Set-Content -LiteralPath (Join-Path $root '.m3_generated_full') -Value $RunId -Encoding ASCII
$env:M3_BUILD_ROOT=$root
function Run-Vivado([string]$Script,[string]$Name,[string[]]$Sentinels){
    $path=Join-Path $m3 "tcl\$Script"
    $output=& $vivado -mode batch -nojournal -nolog -source $path 2>&1
    $code=$LASTEXITCODE
    $output|Set-Content -LiteralPath (Join-Path $root "${Name}_console.txt") -Encoding UTF8
    $output|Select-String 'M3_|ERROR:'|Write-Output
    if($code-ne 0){throw "$Name failed exit=$code"}
    $text=$output-join"`n"
    $critical=@($output|Where-Object{$_-match'^CRITICAL WARNING:'})
    $errors=@($output|Where-Object{$_-match'^ERROR:'})
    if($critical.Count-ne 0-or$errors.Count-ne 0){throw "$Name actual critical/error count=$($critical.Count)/$($errors.Count)"}
    foreach($s in $Sentinels){if($text-notmatch [regex]::Escape($s)){throw "$Name sentinel missing: $s"}}
}
Run-Vivado 'package_m3_ips.tcl' 'package' @('M3_PACKAGE_M2_FROZEN_IP_PASS','M3_PACKAGE_ACQUISITION_IP_PASS')
Run-Vivado 'create_m3_project.tcl' 'create' @('M3_BD_VALIDATE_PASS','M3_ADDRESS_MAP_PASS','M3_DMA_FROZEN_CONFIG_PASS','M3_AUX_RESET_POLARITY_PASS','M3_AN9767_PORT_READBACK_PASS','M3_PROJECT_REBUILD_PASS')
Run-Vivado 'build_m3_full.tcl' 'build' @('M3_IMPLEMENTATION_PASS','M3_TIMING_PASS','M3_DRC_PASS','M3_CONSTRAINT_PASS','M3_CDC_PASS','M3_AN9767_IO_PASS','M3_AN9767_IOB_PASS','M3_AN9767_FABRIC_DSP_PASS','M3_AN9767_OUTPUT_DELAY_PASS','M3_METHODOLOGY_AUDIT_PASS','M3_BITSTREAM_HDF_PASS')
# Vivado 2019.1 write_sysdef emits ps7_summary.html through a literal `NA`
# relative path on Windows. Keep that generated artifact inside M3.
$leakDir=[IO.Path]::GetFullPath((Join-Path $RepoRoot 'NA'))
if(Test-Path -LiteralPath $leakDir){
    $leaked=@(Get-ChildItem -LiteralPath $leakDir -Force)
    if($leaked.Count-ne 1-or$leaked[0].Name-ne'ps7_summary.html'){throw "Unexpected Vivado output outside M3: $leakDir"}
    $hardware=Join-Path $root 'hardware';New-Item -ItemType Directory -Force -Path $hardware|Out-Null
    Move-Item -LiteralPath $leaked[0].FullName -Destination (Join-Path $hardware 'ps7_summary.html') -Force
    Remove-Item -LiteralPath $leakDir -Force
}
$metrics=Get-Content -Raw -LiteralPath (Join-Path $root 'reports\build_metrics.txt')
$gitHead=(& git -C $RepoRoot rev-parse HEAD).Trim()
if($LASTEXITCODE-ne 0-or$gitHead-notmatch'^[0-9a-f]{40}$'){throw 'Unable to resolve Git HEAD'}
$manifestPaths=@(& git -C $RepoRoot ls-files -- 'work/03_m3_an9238_acquisition/rtl' 'work/03_m3_an9238_acquisition/xdc' 'work/03_m3_an9238_acquisition/tcl' 'work/03_m3_an9238_acquisition/tools' 'work/03_m3_an9238_acquisition/sw' 'work/03_m3_an9238_acquisition/config')|Sort-Object
$manifestRows=@($manifestPaths|ForEach-Object{"$_=$((Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $RepoRoot $_)).Hash)"})
$sha=[Security.Cryptography.SHA256]::Create()
try{$manifestHash=([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($manifestRows-join"`n")+"`n")))).Replace('-','')}finally{$sha.Dispose()}
$bit=Join-Path $root 'vivado_project\m3_an9238_acquisition.runs\impl_1\m3_system_wrapper.bit'
$hdf=Join-Path $root 'hardware\m3_system.hdf'
$artifactRows=@(@($bit,$hdf)|ForEach-Object{"$($_)`t$((Get-Item -LiteralPath $_).Length)`t$((Get-FileHash -Algorithm SHA256 -LiteralPath $_).Hash)"})
$consoleFiles=@('package_console.txt','create_console.txt','build_console.txt')|ForEach-Object{Join-Path $root $_}
$criticalCount=@($consoleFiles|ForEach-Object{Get-Content -LiteralPath $_}|Where-Object{$_-match'^CRITICAL WARNING:'}).Count
$errorCount=@($consoleFiles|ForEach-Object{Get-Content -LiteralPath $_}|Where-Object{$_-match'^ERROR:'}).Count
if($criticalCount-ne 0-or$errorCount-ne 0){throw "Unexpected final console severity count=$criticalCount/$errorCount"}
$evidence=Join-Path $m3 "reports\evidence\M3_${RunId}_IMPLEMENTATION_PASS.txt"
@("RUN_ID=$RunId","GIT_HEAD=$gitHead","SOURCE_MANIFEST_SHA256=$manifestHash","TOOL=Vivado 2019.1","PART=xc7z020clg400-2","ACTUAL_CRITICAL_WARNING_COUNT=$criticalCount","ACTUAL_ERROR_COUNT=$errorCount",$metrics.Trim(),'ARTIFACT_SHA256_BEGIN',$artifactRows,'ARTIFACT_SHA256_END','M3_IMPLEMENTATION_PASS')|Set-Content -LiteralPath $evidence -Encoding UTF8
Write-Output 'M3_IMPLEMENTATION_PASS'
Write-Output "EVIDENCE=$evidence"
