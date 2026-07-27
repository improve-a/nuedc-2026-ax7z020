$ErrorActionPreference='Stop'
$M1Root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$RepoRoot=[IO.Path]::GetFullPath((Join-Path $M1Root '..\..'))
$Vivado='E:\vivado\Vivado\2019.1\bin\vivado.bat'
$FrozenBranch='feat/m1-axis-source';$FrozenHead='f4bdb46721b2ddae6bc024b777251f3c61b88bfb'
$A=@('TC17_ALL_PATTERN_SWITCHES','TC18_FIXED_CODE','TC19_COUNTER','TC20_IMPULSE','TC21_PRBS31','TC46_PRBS31_KNOWN_ANSWER')
$B=@('M1B_TC01_ALWAYS_READY_COUNTER','M1B_TC02_ALWAYS_READY_PRBS','M1B_TC03_PERIODIC_BACKPRESSURE','M1B_TC04_RANDOM_BACKPRESSURE_FIXED_SEED','M1B_TC05_RANDOM_BACKPRESSURE_SECOND_SEED','M1B_TC06_LONG_STALL_STABILITY','M1B_TC07_BACK_TO_BACK_THROUGHPUT','M1B_TC08_RESET_WHILE_STREAMING','M1B_TC09_RESET_WHILE_STALLED','M1B_TC10_MIDCYCLE_READY_TOGGLE','M1B_TC11_FIXED_CODE_BACKPRESSURE','M1B_TC12_IMPULSE_BACKPRESSURE','M1B_TC13_START_WHILE_RUNNING_IGNORED','M1B_TC14_RUNTIME_CONFIG_CHANGE_IGNORED','M1B_TC15_READY_HIGH_DURING_START_NO_EARLY_TRANSFER')
$C=@('M1C_TC01_LEN1_SINGLE','M1C_TC02_LEN2_SINGLE_PRBS','M1C_TC03_MAX4096_SINGLE','M1C_TC04_CONT_COUNTER_NO_BUBBLE','M1C_TC05_CONT_PRBS_PERIODIC_BP','M1C_TC06_CONT_IMPULSE_RESET','M1C_TC07_FIXED_RANDOM_BP','M1C_TC08_STALLED_TAIL','M1C_TC09_RESET_MID_PACKET','M1C_TC10_RESET_STALLED_TAIL')
$D=@('M1D_TC01_IDLE_COMMIT_START','M1D_TC02_PENDING_APPLY_SHADOW_ISOLATION','M1D_TC03_STALLED_TAIL_PENDING_CONFLICT','M1D_TC04_DIRECT_TAIL_COMMIT','M1D_TC05_PENDING_TAIL_NEW_COMMIT','M1D_TC06_STOP_MID_WITH_COMMIT','M1D_TC07_STOP_COMMIT_TAIL','M1D_TC08_START_ARBITRATION','M1D_TC09_CONTINUOUS_TRANSITIONS','M1D_TC10_PATTERN_VERSION_SWITCHES','M1D_TC11_STOP_STALLED_TAIL','M1D_TC12_INVALID_COMMIT_NO_CHANGE')
$Seeds=@{'M1B_TC04_RANDOM_BACKPRESSURE_FIXED_SEED'='55AA1234';'M1B_TC05_RANDOM_BACKPRESSURE_SECOND_SEED'='DEADBEEF';'M1B_TC12_IMPULSE_BACKPRESSURE'='13579BDF';'M1C_TC07_FIXED_RANDOM_BP'='6D2B79F5'}
Set-Location $RepoRoot
function Gate([string]$name){
 $br=(git branch --show-current).Trim();$hd=(git rev-parse HEAD).Trim();if($br-ne$FrozenBranch-or$hd-ne$FrozenHead){throw "$name Git identity"}
 git diff --check;if($LASTEXITCODE-ne0){throw "$name diff check"};$s=@(git status --short --untracked-files=all)
 foreach($l in $s){$p=$l.Substring(3);if($p-ne'.gitignore'-and$p-notmatch'^work[\\/]01_m1_axis_source([\\/]|$)'){throw "$name whitelist: $l"}}
 return($s-join'; ')
}
$StartStatus=Gate 'M1-D start'
$RunId='m1_'+(Get-Date -Format 'yyyyMMdd_HHmmss_fff')+'_'+([guid]::NewGuid().ToString('N').Substring(0,8))
$RunRoot=Join-Path $M1Root "build\runs\$RunId";$LogRoot=Join-Path $M1Root "reports\logs\generated\$RunId"
foreach($dirPath in @($RunRoot,$LogRoot)){if(Test-Path $dirPath){throw 'RUN_ID collision'};New-Item -ItemType Directory $dirPath|Out-Null;New-Item -ItemType File (Join-Path $dirPath '.m1_generated_directory')|Out-Null}
$env:M1_RUN_ID=$RunId;$Logs=[ordered]@{}
function Run([string]$case,[string]$tcl,[string]$sentinel){
 $env:M1_SIM_CASE=$case;$env:M1_SEED=if($Seeds.ContainsKey($case)){$Seeds[$case]}else{'00000000'};$log=Join-Path $LogRoot "$case.log"
 & $Vivado -mode batch -nojournal -nolog -source $tcl 2>&1|Tee-Object -FilePath $log|Out-Null;if($LASTEXITCODE-ne0){throw "case failed $case log=$log"}
 $txt=Get-Content $log -Raw;if($txt-notmatch[regex]::Escape("${case}_PASS")){throw "marker missing $case"}
 if(-not(Get-ChildItem $RunRoot -Recurse -Filter $sentinel)){throw "sentinel missing $case"};Write-Host "CASE_PASS $case";return $log
}
foreach($x in $A){$Logs[$x]=Run $x (Join-Path $M1Root 'sim\run_m1a_sim.tcl') 'm1_test.pass'}
foreach($x in $B){$Logs[$x]=Run $x (Join-Path $M1Root 'sim\run_m1b_sim.tcl') 'm1b_test.pass'}
foreach($x in $C){$Logs[$x]=Run $x (Join-Path $M1Root 'sim\run_m1c_sim.tcl') 'm1c_test.pass'}
foreach($x in $D){$Logs[$x]=Run $x (Join-Path $M1Root 'sim\run_m1d_sim.tcl') 'm1d_test.pass'}
$EndStatus=Gate 'M1-D final';$agg=Join-Path $LogRoot 'M1_D_AGGREGATE.log';$lines=[Collections.Generic.List[string]]::new();$lines.Add("M1_RUN_ID=$RunId");$lines.Add('M1_WHITELIST_AUDIT=PASS')
foreach($phase in @(@('M1A',$A),@('M1B',$B),@('M1C',$C),@('M1D',$D))){foreach($x in $phase[1]){$lines.Add("PHASE=$($phase[0]) CASE=$x RESULT=PASS LOG=$($Logs[$x]) SHA256=$((Get-FileHash $Logs[$x] -Algorithm SHA256).Hash)")};switch($phase[0]){'M1A'{$lines.Add('M1_TEST_PATTERN_PASS');$lines.Add('M1_A_ALL_PASS')}'M1B'{$lines.Add('M1_BACKPRESSURE_PASS');$lines.Add('M1_B_ALL_PASS')}'M1C'{$lines.Add('M1_PACKETIZER_PASS');$lines.Add('M1_C_ALL_PASS')}}}
$lines.Add('M1_CONFIG_COMMIT_PASS');$lines.Add('M1_RUN_CONTROL_PASS');$lines.Add('M1_D_ALL_PASS');[IO.File]::WriteAllLines($agg,$lines,[Text.UTF8Encoding]::new($false))
$ev=Join-Path $M1Root "reports\evidence\M1_${RunId}_M1D_PASS.txt";$v=(& $Vivado -version 2>&1|Select-Object -First 1);$e=[Collections.Generic.List[string]]::new()
foreach($z in @('M1-D MACHINE EVIDENCE',"RUN_ID=$RunId","GIT_BRANCH=$FrozenBranch","GIT_HEAD=$FrozenHead",'HEAD_FROZEN_MATCH=YES',"GIT_STATUS_START=$StartStatus","GIT_STATUS_FINAL=$EndStatus",'GIT_DIFF_CHECK=PASS','MODIFICATION_WHITELIST=PASS',"VIVADO_VERSION=$v",'TARGET_PART=xc7z020clg400-2','COMMAND=powershell -NoProfile -ExecutionPolicy Bypass -File work\01_m1_axis_source\tcl\run_m1d.ps1',"RAW_LOG_ROOT=$LogRoot","AGGREGATE_LOG=$agg","AGGREGATE_SHA256=$((Get-FileHash $agg -Algorithm SHA256).Hash)")){$e.Add($z)};foreach($z in $lines){$e.Add($z)};[IO.File]::WriteAllLines($ev,$e,[Text.UTF8Encoding]::new($false))
Write-Output "M1_RUN_ID=$RunId";Write-Output "M1_EVIDENCE=$ev";Write-Output 'M1_CONFIG_COMMIT_PASS';Write-Output 'M1_RUN_CONTROL_PASS';Write-Output 'M1_D_ALL_PASS'
