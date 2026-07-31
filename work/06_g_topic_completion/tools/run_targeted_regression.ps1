$ErrorActionPreference='Stop'
$g=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$repo=(Resolve-Path (Join-Path $g '..\..')).Path
$m3=Join-Path $repo 'work\03_m3_an9238_acquisition'
$m4=Join-Path $repo 'work\04_m4_dc_fir'
$root=Join-Path $g 'generated\targeted_sim'
New-Item -ItemType Directory -Force -Path $root|Out-Null
$xvlog='E:\vivado\Vivado\2019.1\bin\xvlog.bat';$xelab='E:\vivado\Vivado\2019.1\bin\xelab.bat';$xsim='E:\vivado\Vivado\2019.1\bin\xsim.bat'
$sources=@(
 'E:\vivado\Vivado\2019.1\data\ip\xpm\xpm_cdc\hdl\xpm_cdc.sv',
 (Join-Path $m3 'rtl\m3_pkg.sv'),(Join-Path $m3 'rtl\cdc_toggle_sync.sv'),
 (Join-Path $m3 'rtl\m3_capture_controller.sv'),(Join-Path $m3 'rtl\m3_ctrl_regs.sv'),
 (Join-Path $m3 'rtl\adc_test_source.sv'),(Join-Path $m3 'rtl\adc_input_capture.sv'),
 (Join-Path $m3 'rtl\adc_debug_packetizer.sv'),
 (Join-Path $m3 'sim\tb\tb_m3_ctrl_regs.sv'),(Join-Path $m3 'sim\tb\tb_capture_controller_negative.sv'),
 (Join-Path $m3 'sim\tb\tb_adc_input_capture.sv'),(Join-Path $m3 'sim\tb\tb_packetizer_negative.sv'),
 (Join-Path $m4 'rtl\m4_debug_packetizer.sv'),(Join-Path $m4 'rtl\m4_ctrl_regs_axi.sv'),
 (Join-Path $m4 'tb\m4_debug_packetizer_tb.sv'),(Join-Path $m4 'tb\m4_ctrl_regs_tb.sv'),
 'E:\vivado\Vivado\2019.1\data\verilog\src\glbl.v')
Push-Location $root
try{
 & $xvlog --sv @sources;if($LASTEXITCODE-ne 0){throw 'xvlog failed'}
 $tests=@(
   @('tb_m3_ctrl_regs','G_M3_EXTENDED_COUNT_REGS_PASS'),
   @('tb_capture_controller_negative','M3_CAPTURE_CONTROLLER_NEGATIVE_PASS'),
   @('tb_adc_input_capture','M3_ADC_INPUT_CAPTURE_PASS'),
   @('tb_packetizer_negative','M3_PACKETIZER_NEGATIVE_AND_RECOVERY_PASS'),
   @('m4_debug_packetizer_tb','M4_PACKETIZER_RTL_PASS'),
   @('m4_ctrl_regs_tb','M4_CONTROL_REGS_PASS'))
 foreach($test in $tests){
   & $xelab -debug typical -L unisims_ver -top $test[0] -top glbl -snapshot $test[0];if($LASTEXITCODE-ne 0){throw "xelab failed $($test[0])"}
   $out=& $xsim $test[0] -runall;if($LASTEXITCODE-ne 0-or($out-join"`n")-notmatch[regex]::Escape($test[1])){throw "xsim failed/sentinel missing $($test[0])"}
   $out|Set-Content -LiteralPath (Join-Path $root "$($test[0]).log") -Encoding utf8
 }
}finally{Pop-Location}
& 'E:\vivado\Vivado\2019.1\bin\vivado.bat' -mode batch -nojournal -nolog -source (Join-Path $g 'tcl\run_stream_adapter_sim.tcl')
if($LASTEXITCODE-ne 0){throw 'stream adapter sim failed'}
@(
  "SOURCE_COMMIT=$((git -C $repo rev-parse HEAD).Trim())"
  "TEST_COUNT=$($tests.Count+1)"
  ($tests|ForEach-Object{"$($_[0])=$($_[1])"})
  'tb_g_stream_adapters=G_STREAM_ADAPTERS_PASS'
  "G_TARGETED_REGRESSION_PASS tests=$($tests.Count+1)"
)|Set-Content -LiteralPath (Join-Path $root 'targeted_regression_summary.txt') -Encoding utf8
Write-Output "G_TARGETED_REGRESSION_PASS tests=$($tests.Count+1)"
