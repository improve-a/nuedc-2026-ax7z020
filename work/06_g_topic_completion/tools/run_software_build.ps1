$ErrorActionPreference = 'Stop'
$g = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$root = Join-Path $g 'generated\full'
$hdf = Join-Path $root 'hardware\g_system.hdf'
if (-not (Test-Path -LiteralPath $hdf -PathType Leaf)) { throw "HDF missing: $hdf" }
$repo = (Resolve-Path (Join-Path $g '..\..')).Path
$head = (git -C $repo rev-parse HEAD).Trim()
$tree = (git -C $repo rev-parse 'HEAD^{tree}').Trim()
$fullIdentityPath = Join-Path $root 'source_identity.json'
if (-not (Test-Path -LiteralPath $fullIdentityPath -PathType Leaf)) { throw "Full-build identity missing: $fullIdentityPath" }
$fullIdentity = Get-Content -Raw -LiteralPath $fullIdentityPath | ConvertFrom-Json
if ($fullIdentity.source_commit -ne $head -or -not $fullIdentity.worktree_clean) {
    throw "Full-build identity is not clean/current: build=$($fullIdentity.source_commit) head=$head clean=$($fullIdentity.worktree_clean)"
}
$sdk = Join-Path $root 'sdk_workspace'
$sdkFull = [IO.Path]::GetFullPath($sdk)
$rootPrefix = [IO.Path]::GetFullPath($root).TrimEnd('\') + '\'
if (-not $sdkFull.StartsWith($rootPrefix, [StringComparison]::OrdinalIgnoreCase) -or
    [IO.Path]::GetFileName($sdkFull) -ne 'sdk_workspace') {
    throw "Refusing unsafe SDK workspace path: $sdkFull"
}
$marker = Join-Path $sdkFull '.g_sdk_workspace'
if (Test-Path -LiteralPath $sdkFull) {
    if (-not (Test-Path -LiteralPath $marker -PathType Leaf)) {
        throw "Refusing to replace unmarked SDK workspace: $sdkFull"
    }
    Remove-Item -LiteralPath $sdkFull -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $sdk | Out-Null
New-Item -ItemType File -Path $marker | Out-Null
$env:G_HDF = $hdf
$env:G_SDK_ROOT = $sdk
$env:G_GIT_HEAD = $head
$env:G_RUN_ID = 'g_sw_' + (Get-Date -Format 'yyyyMMdd_HHmmss')
$log = Join-Path $root 'reports\software_build_console.txt'
& 'E:\vivado\SDK\2019.1\bin\xsct.bat' (Join-Path $g 'sw\create_g_workspace.tcl') 2>&1 | Tee-Object -FilePath $log
$xsctExit = $LASTEXITCODE
if ($xsctExit -ne 0) { throw "XSCT failed: $xsctExit" }
$elf = Join-Path $sdk 'g_app\Debug\g_app.elf'
if (-not (Test-Path -LiteralPath $elf -PathType Leaf)) { throw "ELF missing after XSCT: $elf" }
$identity = [ordered]@{
    run_id = $env:G_RUN_ID
    source_commit = $head
    source_tree = $tree
    full_build_run_id = $fullIdentity.run_id
    hdf_sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $hdf).Hash.ToLowerInvariant()
    elf_sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $elf).Hash.ToLowerInvariant()
    utc = (Get-Date).ToUniversalTime().ToString('o')
}
$identity | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $root 'software_identity.json') -Encoding utf8
Write-Output "G_SOFTWARE_BUILD_SCRIPT_PASS RUN_ID=$($env:G_RUN_ID) ELF=$elf"
