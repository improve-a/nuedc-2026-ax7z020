param(
    [string]$RepoRoot="",
    [string]$VivadoRoot="E:\vivado\Vivado\2019.1",
    [string]$RunId=""
)
$ErrorActionPreference='Stop'
if([string]::IsNullOrWhiteSpace($RepoRoot)){$RepoRoot=(Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path}
$g=Join-Path $RepoRoot 'work\06_g_topic_completion'
if([string]::IsNullOrWhiteSpace($RunId)){$RunId='g_full_{0}' -f (Get-Date -Format 'yyyyMMdd_HHmmss')}
$root=[IO.Path]::GetFullPath((Join-Path $g 'generated\full'))
$safe=[IO.Path]::GetFullPath((Join-Path $g 'generated'))
if(-not $root.StartsWith($safe+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw "unsafe root $root"}
if(Test-Path -LiteralPath $root){Remove-Item -LiteralPath $root -Recurse -Force}
New-Item -ItemType Directory -Force -Path $root|Out-Null
Set-Content -LiteralPath (Join-Path $root '.g_generated_full') -Value $RunId -Encoding ascii
$sourceCommit=(git -C $RepoRoot rev-parse HEAD).Trim()
$sourceTree=(git -C $RepoRoot rev-parse 'HEAD^{tree}').Trim()
$sourceStatus=@(git -C $RepoRoot status --porcelain=v1 --untracked-files=all)
$identity=[ordered]@{
    run_id=$RunId
    source_commit=$sourceCommit
    source_tree=$sourceTree
    worktree_clean=($sourceStatus.Count -eq 0)
    worktree_status=$sourceStatus
    utc=(Get-Date).ToUniversalTime().ToString('o')
}
$identity|ConvertTo-Json -Depth 4|Set-Content -LiteralPath (Join-Path $root 'source_identity.json') -Encoding utf8
$env:G_BUILD_ROOT=$root
$vivado=Join-Path $VivadoRoot 'bin\vivado.bat'
foreach($script in @('package_g_ips.tcl','create_g_project.tcl','build_g_full.tcl')){
    $name=[IO.Path]::GetFileNameWithoutExtension($script)
    $log=Join-Path $root "${name}_console.txt"
    & $vivado -mode batch -nojournal -nolog -source (Join-Path $g "tcl\$script") 2>&1 | Tee-Object -FilePath $log
    if($LASTEXITCODE-ne 0){throw "$script failed exit=$LASTEXITCODE"}
    if(Select-String -LiteralPath $log -Pattern '^ERROR:'){throw "$script emitted ERROR"}
    if(Select-String -LiteralPath $log -Pattern '^CRITICAL WARNING:'){throw "$script emitted CRITICAL WARNING"}
}
Write-Output "G_FULL_BUILD_SCRIPT_PASS RUN_ID=$RunId ROOT=$root"
