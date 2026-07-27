param([Parameter(Mandatory=$true)][string]$RunId)
$ErrorActionPreference='Stop'
$m3Root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$generated=Join-Path $m3Root 'generated'
$hdf=Join-Path $generated 'full\hardware\m3_system.hdf'
$sdkReal=Join-Path $generated "sdk\$RunId"
$logRoot=Join-Path $generated "logs\$RunId"
$xsct='E:\vivado\SDK\2019.1\bin\xsct.bat'
$objdump='E:\vivado\SDK\2019.1\gnu\aarch32\nt\gcc-arm-none-eabi\bin\arm-none-eabi-objdump.exe'
foreach($p in @($hdf,$xsct,$objdump)){if(-not(Test-Path -LiteralPath $p -PathType Leaf)){throw "Required input missing: $p"}}
foreach($d in @($sdkReal,$logRoot)){New-Item -ItemType Directory -Force -Path $d|Out-Null}
Set-Content -LiteralPath (Join-Path $sdkReal '.m3_generated_directory') -Value $RunId -Encoding ascii
$env:M3_RUN_ID=$RunId;$env:M3_HDF=$hdf;$env:M3_GENERATED_ROOT=$generated
$sdkDrive='S:'
if(Test-Path "$sdkDrive\"){throw "$sdkDrive already in use; cannot create short SDK path"}
& subst.exe $sdkDrive $sdkReal
if($LASTEXITCODE -ne 0){throw 'Failed to create short SDK path'}
try{
    $env:M3_SDK_ROOT="$sdkDrive\"
    & $xsct (Join-Path $m3Root 'sw\create_m3_workspace.tcl') 2>&1 | Tee-Object -FilePath (Join-Path $logRoot 'M3_SDK_BUILD.log')
    if($LASTEXITCODE -ne 0){throw 'XSCT software build failed'}
}finally{
    $env:M3_SDK_ROOT=$sdkReal
    & subst.exe $sdkDrive /D|Out-Null
}
$buildLog=Join-Path $logRoot 'M3_SDK_BUILD.log'
if(-not(Select-String -LiteralPath $buildLog -SimpleMatch 'M3_SOFTWARE_BUILD_PASS')){throw 'Software pass sentinel missing'}
$elf=Join-Path $sdkReal 'm3_app\Debug\m3_app.elf'
$map=Join-Path $sdkReal 'm3_app\Debug\m3_app.map'
$xp=Join-Path $sdkReal 'm3_app_bsp\ps7_cortexa9_0\include\xparameters.h'
& $objdump -h -t $elf 2>&1 | Set-Content -LiteralPath $map -Encoding ascii
if($LASTEXITCODE -ne 0){throw 'objdump failed'}
$sections=& $objdump -h $elf 2>&1
$loadSections=@('.text','.init','.fini','.rodata','.mmu_tbl','.data','.eh_frame','.ARM.exidx','.ARM.extab','.sbss2','.sbss','.bss','.heap','.stack')
$audit=@()
foreach($s in $loadSections){
    $line=$sections|Where-Object {$_ -match "^\s*\d+\s+$([regex]::Escape($s))\s+"}|Select-Object -First 1
    if(-not $line){continue};$parts=($line.Trim()-split '\s+');$size=[Convert]::ToUInt64($parts[2],16);$addr=[Convert]::ToUInt64($parts[3],16)
    if($addr-ge 0x30000-or($addr+$size)-gt 0x30000){throw "OCM audit failed $s"};$audit+="$s`t0x$($addr.ToString('X8'))`t0x$($size.ToString('X8'))"
}
if($audit.Count-lt 6){throw 'Insufficient OCM section evidence'}
$audit|Set-Content -LiteralPath (Join-Path $logRoot 'm3_ocm_link_audit.txt') -Encoding ascii
$xpt=Get-Content -LiteralPath $xp -Raw
foreach($pattern in @('XPAR_M3_TOP_0.*BASEADDR','XPAR_M2_STREAM_SUBSYSTEM_0.*BASEADDR','XPAR_AXIDMA_0_DEVICE_ID','XPAR_FABRIC_AXI_DMA_0_S2MM_INTROUT')){if($xpt-notmatch$pattern){throw "xparameters audit missing $pattern"}}
$arts=@($hdf,$elf,$map,$xp);$rows=foreach($f in $arts){$i=Get-Item -LiteralPath $f;"$($i.FullName)`t$($i.Length)`t$((Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash)"}
$rows|Set-Content -LiteralPath (Join-Path $logRoot 'm3_software_artifacts_sha256.txt') -Encoding utf8
$evidence=Join-Path $m3Root "reports\evidence\M3_${RunId}_SOFTWARE_BUILD_PASS.txt"
@("RUN_ID=$RunId","M3_SOFTWARE_BUILD_PASS","M3_OCM_LINK_AUDIT_PASS","ELF=$elf","HDF=$hdf")|Set-Content -LiteralPath $evidence -Encoding ascii
Write-Output "M3_SOFTWARE_BUILD_PASS`nEVIDENCE=$evidence"
