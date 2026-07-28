param(
    [string]$RepoRoot="",
    [string]$VivadoRoot="E:\vivado\Vivado\2019.1",
    [string]$RunId=""
)
$ErrorActionPreference='Stop'
if([string]::IsNullOrWhiteSpace($RepoRoot)){$RepoRoot=(Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path}
$RepoRoot=(Resolve-Path -LiteralPath $RepoRoot).Path
$m3=Join-Path $RepoRoot 'work\03_m3_an9238_acquisition'
if([string]::IsNullOrWhiteSpace($RunId)){$RunId='dev_m3_ooc_{0}' -f (Get-Date -Format 'yyyyMMdd_HHmmss_fff')}
$vivado=Join-Path $VivadoRoot 'bin\vivado.bat'
if(-not(Test-Path -LiteralPath $vivado)){throw "Vivado missing: $vivado"}
$root=[IO.Path]::GetFullPath((Join-Path $m3 'generated\ooc'))
$generated=[IO.Path]::GetFullPath((Join-Path $m3 'generated'))
if(-not $root.StartsWith($generated+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw "unsafe OOC root $root"}
if(Test-Path -LiteralPath $root){Remove-Item -LiteralPath $root -Recurse -Force}
New-Item -ItemType Directory -Path $root|Out-Null
Set-Content -LiteralPath (Join-Path $root '.m3_generated_ooc') -Value $RunId -Encoding ASCII
$env:M3_OOC_ROOT=$root
$log=Join-Path $root 'ooc_console.txt'
$output=& $vivado -mode batch -nojournal -nolog -source (Join-Path $m3 'tcl\run_ooc_synth.tcl') 2>&1
$code=$LASTEXITCODE
$output|Set-Content -LiteralPath $log -Encoding UTF8
$output|Select-String 'M3_OOC_TOP_PASS|M3_OOC_SYNTH_PASS|ERROR:'|Write-Output
if($code-ne 0){throw "Vivado OOC failed exit=$code log=$log"}
$text=$output-join"`n"
if($text-notmatch 'M3_OOC_SYNTH_PASS'){throw 'M3 OOC PASS sentinel missing'}
foreach($top in 'an9767_ctrl_cdc','an9767_test_source','an9767_dac1_interface','adc_input_capture','adc_async_fifo','sample_format','adc_debug_packetizer','m3_dma_source_mux','m3_ctrl_regs','m3_top'){
    if($text-notmatch [regex]::Escape("M3_OOC_TOP_PASS top=$top")){throw "OOC top sentinel missing: $top"}
}
$gitHead=(& git -C $RepoRoot rev-parse HEAD).Trim()
if($LASTEXITCODE-ne 0-or$gitHead-notmatch'^[0-9a-f]{40}$'){throw 'Unable to resolve Git HEAD'}
$sourcePaths=@(& git -C $RepoRoot ls-files -- 'work/03_m3_an9238_acquisition/rtl' 'work/03_m3_an9238_acquisition/tcl/run_ooc_synth.tcl' 'work/03_m3_an9238_acquisition/tools/run_ooc_synth.ps1')|Sort-Object
$sourceRows=@($sourcePaths|ForEach-Object{"$_=$((Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $RepoRoot $_)).Hash)"})
$evidence=Join-Path $m3 "reports\evidence\M3_${RunId}_OOC_PASS.txt"
@("RUN_ID=$RunId","GIT_HEAD=$gitHead","TOOL=Vivado 2019.1","PART=xc7z020clg400-2",'SOURCE_SHA256_BEGIN',$sourceRows,'SOURCE_SHA256_END','M3_OOC_SYNTH_PASS')|Set-Content -LiteralPath $evidence -Encoding UTF8
Write-Output 'M3_OOC_SYNTH_PASS'
Write-Output "EVIDENCE=$evidence"
