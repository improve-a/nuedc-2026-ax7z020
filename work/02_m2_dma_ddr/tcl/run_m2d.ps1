$ErrorActionPreference='Stop'
foreach($n in @('M2_RUN_ID','M2_RUN_KIND','M2_BUILD_ROOT','M2_SDK_ROOT','M2_LOG_ROOT')){if([string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($n))){throw "$n required"}}
$M2Root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$Vivado='E:\vivado\Vivado\2019.1\bin\vivado.bat'
$Xsct='E:\vivado\SDK\2019.1\bin\xsct.bat'
$Objdump='E:\vivado\SDK\2019.1\gnu\aarch32\nt\gcc-arm-none-eabi\bin\arm-none-eabi-objdump.exe'
foreach($p in @($Vivado,$Xsct,$Objdump)){if(-not(Test-Path -LiteralPath $p -PathType Leaf)){throw "Tool missing $p"}}
function Invoke-Logged([string]$exe,[string[]]$Arguments,[string]$log){
    & $exe @Arguments 2>&1 | Tee-Object -FilePath $log
    if($LASTEXITCODE -ne 0){throw "Command failed exit=$LASTEXITCODE log=$log"}
}
Invoke-Logged $Vivado @('-mode','batch','-nojournal','-nolog','-source',(Join-Path $PSScriptRoot 'build_m2.tcl')) (Join-Path $env:M2_LOG_ROOT 'M2D_BUILD.log')
$buildLog=Join-Path $env:M2_LOG_ROOT 'M2D_BUILD.log'
foreach($m in @('M2D_SYNTHESIS_PASS','M2D_IMPLEMENTATION_PASS','M2D_TIMING_PASS','M2D_DRC_PASS','M2D_BITSTREAM_PASS')){if(-not(Select-String -LiteralPath $buildLog -SimpleMatch $m)){throw "Missing $m"}}
Invoke-Logged $Vivado @('-mode','batch','-nojournal','-nolog','-source',(Join-Path $PSScriptRoot 'export_m2_hardware.tcl')) (Join-Path $env:M2_LOG_ROOT 'M2D_EXPORT.log')
if(-not(Select-String -LiteralPath (Join-Path $env:M2_LOG_ROOT 'M2D_EXPORT.log') -SimpleMatch 'M2D_HARDWARE_EXPORT_PASS')){throw 'Missing export pass'}
$sdkRealRoot=$env:M2_SDK_ROOT
$sdkDrive='R:'
if(Test-Path "$sdkDrive\"){throw "$sdkDrive already in use; cannot create short SDK path"}
& subst.exe $sdkDrive $sdkRealRoot
if($LASTEXITCODE -ne 0){throw 'Failed to create short SDK workspace mapping'}
try{
    $env:M2_SDK_ROOT="$sdkDrive\"
    Invoke-Logged $Xsct @((Join-Path $M2Root 'sw\create_m2_workspace.tcl')) (Join-Path $env:M2_LOG_ROOT 'M2D_SDK_BUILD.log')
} finally {
    $env:M2_SDK_ROOT=$sdkRealRoot
    & subst.exe $sdkDrive /D | Out-Null
}
if(-not(Select-String -LiteralPath (Join-Path $env:M2_LOG_ROOT 'M2D_SDK_BUILD.log') -SimpleMatch 'M2D_SOFTWARE_BUILD_PASS')){throw 'Missing software pass'}

$elf=Join-Path $env:M2_SDK_ROOT 'm2_app\Debug\m2_app.elf'
$map=Join-Path $env:M2_SDK_ROOT 'm2_app\Debug\m2_app.map'
& $Objdump -h -t $elf 2>&1 | Set-Content -LiteralPath $map -Encoding ascii
if($LASTEXITCODE -ne 0 -or -not(Test-Path -LiteralPath $map) -or (Get-Item $map).Length -eq 0){throw 'ELF map generation failed'}
$sections=& $Objdump -h $elf 2>&1
if($LASTEXITCODE -ne 0){throw 'objdump section audit failed'}
$loadSections=@('.text','.init','.fini','.rodata','.mmu_tbl','.data','.eh_frame','.ARM.exidx','.ARM.extab','.sbss2','.sbss','.bss','.heap','.stack')
$audit=@(); foreach($s in $loadSections){
    $line=$sections | Where-Object {$_ -match "^\s*\d+\s+$([regex]::Escape($s))\s+"} | Select-Object -First 1
    if(-not $line){continue}
    $parts=($line.Trim() -split '\s+'); $size=[Convert]::ToUInt64($parts[2],16); $addr=[Convert]::ToUInt64($parts[3],16)
    if($addr -ge 0x30000 -or ($addr+$size) -gt 0x30000){throw "OCM audit failed $s addr=$($parts[3]) size=$($parts[2])"}
    $audit+="$s`t0x$($addr.ToString('X8'))`t0x$($size.ToString('X8'))"
}
if(($audit | Measure-Object).Count -lt 6){throw 'Insufficient OCM section evidence'}
$audit | Set-Content -LiteralPath (Join-Path $env:M2_LOG_ROOT 'm2d_ocm_link_audit.txt') -Encoding ascii
Set-Content -LiteralPath (Join-Path $env:M2_LOG_ROOT 'M2D_OCM_LINK_AUDIT_PASS.txt') -Value 'M2D_OCM_LINK_AUDIT_PASS' -Encoding ascii

$xp=Join-Path $env:M2_SDK_ROOT 'm2_app_bsp\ps7_cortexa9_0\include\xparameters.h'
$xpt=Get-Content -LiteralPath $xp -Raw
function MacroHex([string]$name){$m=[regex]::Match($xpt,"(?m)^#define\s+$name\s+(0x[0-9A-Fa-f]+)"); if(-not$m.Success){throw "Macro missing $name"}; return [Convert]::ToUInt64($m.Groups[1].Value.Substring(2),16)}
$ddrBase=MacroHex 'XPAR_PS7_DDR_0_S_AXI_BASEADDR'; $ddrHigh=MacroHex 'XPAR_PS7_DDR_0_S_AXI_HIGHADDR'
if($xpt -notmatch 'XPAR_M2_STREAM_SUBSYSTEM_0' -or $xpt -notmatch 'XPAR_AXIDMA_0_DEVICE_ID' -or $xpt -notmatch 'XPAR_FABRIC_AXI_DMA_0_S2MM_INTROUT_INTR'){throw 'Required generated M2/DMA/IRQ macro missing'}
$slot=[uint64]16512; $margin=[uint64](1MB); $endExclusive=$ddrHigh+1
if($endExclusive -le ($ddrBase+$margin+3*$slot)){throw 'DDR range too small'}
$a=$endExclusive-$margin-3*$slot; $a=$a-($a%64); $b=$a+$slot; $s=$b+$slot
if(($a%64)-ne 0 -or $a-lt$ddrBase -or ($s+$slot-1)-gt$ddrHigh -or $b-lt($a+$slot) -or $s-lt($b+$slot)){throw 'DDR slot audit failed'}
$ddrEvidence=@("DDR_BASE_MACRO=XPAR_PS7_DDR_0_S_AXI_BASEADDR","DDR_HIGH_MACRO=XPAR_PS7_DDR_0_S_AXI_HIGHADDR","DDR_BASE=0x$($ddrBase.ToString('X8'))","DDR_HIGH=0x$($ddrHigh.ToString('X8'))","SLOT_BYTES=$slot","BUFFER_A=0x$($a.ToString('X8'))","BUFFER_B=0x$($b.ToString('X8'))","SACRIFICIAL=0x$($s.ToString('X8'))")
$ddrEvidence | Set-Content -LiteralPath (Join-Path $env:M2_LOG_ROOT 'm2d_ddr_range_audit.txt') -Encoding ascii
Set-Content -LiteralPath (Join-Path $env:M2_LOG_ROOT 'M2D_DDR_RANGE_AUDIT_PASS.txt') -Value 'M2D_DDR_RANGE_AUDIT_PASS' -Encoding ascii

$artifactFile=Join-Path $env:M2_LOG_ROOT 'm2d_artifacts_sha256.txt'
$arts=@((Join-Path $env:M2_BUILD_ROOT 'vivado_project\m2_dma_ddr.runs\impl_1\m2_system_wrapper.bit'),(Join-Path $env:M2_BUILD_ROOT 'hardware\m2_system.hdf'),$elf,$map,$xp)
$rows=foreach($f in $arts){if(-not(Test-Path -LiteralPath $f) -or (Get-Item $f).Length -eq 0){throw "Artifact missing $f"}; $i=Get-Item $f; "$($i.FullName)`t$($i.Length)`t$($i.LastWriteTimeUtc.ToString('o'))`t$((Get-FileHash $f -Algorithm SHA256).Hash)"}
$rows | Set-Content -LiteralPath $artifactFile -Encoding utf8
foreach($m in @('M2D_SYNTHESIS_PASS','M2D_IMPLEMENTATION_PASS','M2D_TIMING_PASS','M2D_DRC_PASS','M2D_BITSTREAM_PASS','M2D_HARDWARE_EXPORT_PASS','M2D_SOFTWARE_BUILD_PASS')){Set-Content -LiteralPath (Join-Path $env:M2_LOG_ROOT "$m.txt") -Value $m -Encoding ascii}
Set-Content -LiteralPath (Join-Path $env:M2_LOG_ROOT 'M2D_OFFLINE_PASS.txt') -Value 'M2D_OFFLINE_PASS' -Encoding ascii
if($env:M2_RUN_KIND -eq 'FINAL'){Set-Content -LiteralPath (Join-Path $env:M2_LOG_ROOT 'M2_OFFLINE_ALL_PASS.txt') -Value 'M2_OFFLINE_ALL_PASS' -Encoding ascii}
Write-Output 'M2D_OFFLINE_PASS'
