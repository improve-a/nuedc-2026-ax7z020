param([string]$RepoRoot="")
$ErrorActionPreference='Stop'
if([string]::IsNullOrWhiteSpace($RepoRoot)){$RepoRoot=(Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path}
$g=Join-Path $RepoRoot 'work\06_g_topic_completion'
$full=Join-Path $g 'generated\full'
$head=(git -C $RepoRoot rev-parse HEAD).Trim()
$tree=(git -C $RepoRoot rev-parse 'HEAD^{tree}').Trim()
$short=$head.Substring(0,12)

# Evidence from an attempted board smoke may already be untracked.  No source,
# script, constraint, or document is allowed to differ from the frozen commit.
$status=@(git -C $RepoRoot status --porcelain=v1 --untracked-files=all)
$unexpected=@($status|Where-Object{$_ -notmatch '^\?\? work/06_g_topic_completion/evidence/'})
if($unexpected.Count){throw "Source tree changed after freeze: $($unexpected -join '; ')"}

$sourceIdentityPath=Join-Path $full 'source_identity.json'
$softwareIdentityPath=Join-Path $full 'software_identity.json'
foreach($p in @($sourceIdentityPath,$softwareIdentityPath)){if(-not(Test-Path -LiteralPath $p -PathType Leaf)){throw "Identity missing: $p"}}
$sourceIdentity=Get-Content -Raw -LiteralPath $sourceIdentityPath|ConvertFrom-Json
$softwareIdentity=Get-Content -Raw -LiteralPath $softwareIdentityPath|ConvertFrom-Json
if($sourceIdentity.source_commit-ne$head-or$sourceIdentity.source_tree-ne$tree-or-not$sourceIdentity.worktree_clean){throw 'Full build is not bound to the frozen clean source'}
if($softwareIdentity.source_commit-ne$head-or$softwareIdentity.source_tree-ne$tree-or$softwareIdentity.full_build_run_id-ne$sourceIdentity.run_id){throw 'Software build is not bound to the full build/source'}

$bit=Join-Path $full 'vivado_project\g_topic_completion.runs\impl_1\g_system_wrapper.bit'
$hdf=Join-Path $full 'hardware\g_system.hdf'
$elf=Join-Path $full 'sdk_workspace\g_app\Debug\g_app.elf'
foreach($p in @($bit,$hdf,$elf)){if(-not(Test-Path -LiteralPath $p -PathType Leaf)){throw "Artifact missing: $p"}}

$target=Join-Path $g "evidence\final_$short"
if(Test-Path -LiteralPath $target){throw "Evidence target already exists: $target"}
New-Item -ItemType Directory -Path $target|Out-Null
$reportNames=@('build_metrics.txt','timing_summary.rpt','cdc.rpt','drc.rpt','methodology.rpt','utilization.rpt','io.rpt','clocks.rpt','check_timing.rpt','software_build_console.txt')
foreach($name in $reportNames){
    $source=Join-Path $full "reports\$name"
    if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw "Report missing: $source"}
    Copy-Item -LiteralPath $source -Destination (Join-Path $target $name)
}
foreach($name in @('package_g_ips_console.txt','create_g_project_console.txt','build_g_full_console.txt')){
    $source=Join-Path $full $name
    if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw "Build console missing: $source"}
    Copy-Item -LiteralPath $source -Destination (Join-Path $target $name)
}
Copy-Item -LiteralPath $sourceIdentityPath -Destination (Join-Path $target 'source_identity.json')
Copy-Item -LiteralPath $softwareIdentityPath -Destination (Join-Path $target 'software_identity.json')
$targeted=Join-Path $g 'generated\targeted_sim\targeted_regression_summary.txt'
if(-not(Test-Path -LiteralPath $targeted -PathType Leaf)){throw "Targeted regression summary missing: $targeted"}
Copy-Item -LiteralPath $targeted -Destination (Join-Path $target 'targeted_regression_summary.txt')
$sizeFile=Join-Path $full 'sdk_workspace\g_app\Debug\g_app.elf.size'
if(Test-Path -LiteralPath $sizeFile -PathType Leaf){Copy-Item -LiteralPath $sizeFile -Destination (Join-Path $target 'g_app.elf.size')}

function Artifact([string]$path){
    $item=Get-Item -LiteralPath $path
    [ordered]@{path=$item.FullName;bytes=$item.Length;sha256=(Get-FileHash -Algorithm SHA256 -LiteralPath $path).Hash.ToLowerInvariant()}
}
$copied=@()
Get-ChildItem -LiteralPath $target -File|Sort-Object Name|ForEach-Object{$copied+=[ordered]@{name=$_.Name;bytes=$_.Length;sha256=(Get-FileHash -Algorithm SHA256 -LiteralPath $_.FullName).Hash.ToLowerInvariant()}}
$lab=@()
$labRoot=Join-Path $g 'evidence\lab'
if(Test-Path -LiteralPath $labRoot){
    Get-ChildItem -LiteralPath $labRoot -Filter manifest.json -File -Recurse|Sort-Object FullName|ForEach-Object{
        $lab+=[ordered]@{path=$_.FullName.Substring($RepoRoot.Length+1).Replace('\','/');sha256=(Get-FileHash -Algorithm SHA256 -LiteralPath $_.FullName).Hash.ToLowerInvariant()}
    }
}
$manifest=[ordered]@{
    schema='g-topic-final-evidence-v1'
    utc=(Get-Date).ToUniversalTime().ToString('o')
    source_commit=$head
    source_tree=$tree
    source_clean_before_evidence=($unexpected.Count-eq 0)
    full_build_run_id=$sourceIdentity.run_id
    software_build_run_id=$softwareIdentity.run_id
    bitstream=Artifact $bit
    hdf=Artifact $hdf
    elf=Artifact $elf
    copied_reports=$copied
    lab_manifests=$lab
    qspi_or_flash_written=$false
}
$manifest|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $target 'manifest.json') -Encoding utf8
Write-Output "G_FINAL_EVIDENCE_COLLECT_PASS SOURCE=$head TARGET=$target"
