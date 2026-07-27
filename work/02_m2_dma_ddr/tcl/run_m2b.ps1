$ErrorActionPreference='Stop'
foreach($n in @('M2_RUN_ID','M2_RUN_KIND','M2_BUILD_ROOT','M2_LOG_ROOT')){if([string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($n))){throw "$n required"}}
$M2Root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$RepoRoot=[IO.Path]::GetFullPath((Join-Path $M2Root '..\..'))
$Xvlog='E:\vivado\Vivado\2019.1\bin\xvlog.bat'
$Xelab='E:\vivado\Vivado\2019.1\bin\xelab.bat'
$Xsim='E:\vivado\Vivado\2019.1\bin\xsim.bat'
$Vivado='E:\vivado\Vivado\2019.1\bin\vivado.bat'
foreach($p in @($Xvlog,$Xelab,$Xsim,$Vivado)){if(-not(Test-Path -LiteralPath $p -PathType Leaf)){throw "Tool missing $p"}}
$buildRoot=$env:M2_BUILD_ROOT; $logRoot=$env:M2_LOG_ROOT
$sources=@(
    "$RepoRoot\work\01_m1_axis_source\rtl\m1_axis_source_pkg.sv",
    "$RepoRoot\work\01_m1_axis_source\rtl\m1_pattern_engine.sv",
    "$RepoRoot\work\01_m1_axis_source\rtl\m1_status_error.sv",
    "$RepoRoot\work\01_m1_axis_source\rtl\m1_packet_source.sv",
    "$RepoRoot\work\01_m1_axis_source\rtl\m1_top.sv",
    "$M2Root\rtl\m2_axis_dma_adapter.sv","$M2Root\rtl\m2_source_reset_ctrl.sv",
    "$M2Root\rtl\m2_ctrl_regs_axi.sv","$M2Root\rtl\m2_stream_subsystem.sv",
    "$M2Root\sim\m2_axi_lite_bfm.sv","$M2Root\sim\m2_axis_sink_model.sv","$M2Root\sim\m2_assertions.sv")

function Invoke-Logged([string]$exe,[string[]]$Arguments,[string]$log){
    & $exe @Arguments 2>&1 | Tee-Object -FilePath $log
    if($LASTEXITCODE -ne 0){throw "Command failed exit=$LASTEXITCODE log=$log"}
}
function Run-Sim([string]$name,[string]$top,[string]$tb,[string]$simSeed){
    $dir=Join-Path $buildRoot "m2b\$name"; New-Item -ItemType Directory -Path $dir -Force | Out-Null
    Push-Location $dir
    try{
        $compileArgs=@('-sv')+$sources+@($tb)
        Invoke-Logged $Xvlog $compileArgs (Join-Path $logRoot "M2B_${name}_xvlog.log")
        Invoke-Logged $Xelab @($top,'-debug','typical','-s',"${name}_sim") (Join-Path $logRoot "M2B_${name}_xelab.log")
        $runArgs=@("${name}_sim",'-R')
        if(-not [string]::IsNullOrWhiteSpace($simSeed)){$runArgs+=@('-sv_seed',$simSeed)}
        Invoke-Logged $Xsim $runArgs (Join-Path $logRoot "M2B_${name}_xsim.log")
    } finally {Pop-Location}
}

$seeds=@('13579BDF','13579BDF','2468ACE1','55AA1234','6D2B79F5')
$ctrlLogs=@()
for($i=0;$i -lt $seeds.Count;$i++){
    $name="ctrl_$($i+1)"
    $seedDecimal=[Convert]::ToUInt32($seeds[$i],16)
    Run-Sim $name 'tb_m2_ctrl_regs' "$M2Root\sim\tb_m2_ctrl_regs.sv" "$seedDecimal"
    $log=Join-Path $logRoot "M2B_${name}_xsim.log"; $ctrlLogs+=$log
    if(-not(Select-String -LiteralPath $log -SimpleMatch 'M2B_CTRL_REGS_PASS')){throw "Missing CTRL PASS $name"}
    Set-Content -LiteralPath (Join-Path $logRoot "M2B_${name}_PASS.txt") -Value "M2B_CTRL_CASE_PASS seed=$($seeds[$i])" -Encoding ascii
}
$sig1=(Select-String -LiteralPath $ctrlLogs[0] -Pattern 'M2B_CTRL_SIGNATURE.*').Line
$sig2=(Select-String -LiteralPath $ctrlLogs[1] -Pattern 'M2B_CTRL_SIGNATURE.*').Line
if($sig1 -ne $sig2){throw "Repeated seed signature mismatch: $sig1 / $sig2"}
Run-Sim 'stream' 'tb_m2_stream_subsystem' "$M2Root\sim\tb_m2_stream_subsystem.sv" ''
$streamLog=Join-Path $logRoot 'M2B_stream_xsim.log'
if(-not(Select-String -LiteralPath $streamLog -SimpleMatch 'M2B_AXIS_ADAPTER_PASS')){throw 'Missing stream PASS'}

$env:M2_OOC_ROOT=Join-Path $buildRoot 'm2b\ooc'
New-Item -ItemType Directory -Path $env:M2_OOC_ROOT -Force | Out-Null
Invoke-Logged $Vivado @('-mode','batch','-nojournal','-nolog','-source',(Join-Path $PSScriptRoot 'run_m2b_ooc.tcl')) (Join-Path $logRoot 'M2B_OOC_SYNTH.log')
$oocLog=Join-Path $logRoot 'M2B_OOC_SYNTH.log'
if(-not(Select-String -LiteralPath $oocLog -SimpleMatch 'M2B_OOC_SYNTHESIS_PASS')){throw 'Missing OOC PASS'}

Set-Content -LiteralPath (Join-Path $logRoot 'M2B_CTRL_REGS_PASS.txt') -Value 'M2B_CTRL_REGS_PASS' -Encoding ascii
Set-Content -LiteralPath (Join-Path $logRoot 'M2B_AXIS_ADAPTER_PASS.txt') -Value 'M2B_AXIS_ADAPTER_PASS' -Encoding ascii
Set-Content -LiteralPath (Join-Path $logRoot 'M2B_RANDOM_REGRESSION_PASS.txt') -Value "M2B_RANDOM_REGRESSION_PASS seeds=4 repeat=13579BDF" -Encoding ascii
Set-Content -LiteralPath (Join-Path $logRoot 'M2B_OOC_SYNTHESIS_PASS.txt') -Value 'M2B_OOC_SYNTHESIS_PASS' -Encoding ascii
Set-Content -LiteralPath (Join-Path $logRoot 'M2B_ALL_PASS.txt') -Value 'M2B_ALL_PASS' -Encoding ascii
Write-Output 'M2B_ALL_PASS'
