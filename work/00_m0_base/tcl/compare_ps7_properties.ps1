param([string]$RunId = $env:M0_RUN_ID)

$ErrorActionPreference = 'Stop'
$M0Root = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if ([string]::IsNullOrWhiteSpace($RunId)) { throw 'M0_RUN_ID is required' }
if ($RunId -notmatch '^m0_[0-9]{8}_[0-9]{6}$') { throw "Unsafe M0_RUN_ID: $RunId" }

$RunRoot = [System.IO.Path]::GetFullPath((Join-Path $M0Root "build\runs\$RunId"))
$Marker = Join-Path $RunRoot '.m0_generated_directory'
$SourcePath = Join-Path $M0Root 'config\ax7z020_ps7_properties.tcl'
$FinalPath = Join-Path $RunRoot 'reports\m0_ps7_final_properties.txt'
$EvidencePath = Join-Path $RunRoot 'reports\ps7_property_diff_raw.txt'
if (-not (Test-Path -LiteralPath $Marker -PathType Leaf)) { throw "Unsafe or missing M0 run directory: $RunRoot" }
foreach ($Path in @($SourcePath,$FinalPath)) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "PS7 comparison input missing: $Path" }
}

$Source = [System.Collections.Generic.Dictionary[string,string]]::new([System.StringComparer]::Ordinal)
$Final = [System.Collections.Generic.Dictionary[string,string]]::new([System.StringComparer]::Ordinal)
$SourceDuplicates = [System.Collections.Generic.List[string]]::new()
$FinalDuplicates = [System.Collections.Generic.List[string]]::new()
$SourcePart = $null
$SourceVlnv = $null

foreach ($Line in Get-Content -LiteralPath $SourcePath) {
    if ($Line -match '^# M0_SOURCE_PART=(.+)$') { $SourcePart = $Matches[1]; continue }
    if ($Line -match '^# M0_SOURCE_VLNV=(.+)$') { $SourceVlnv = $Matches[1]; continue }
    if ($Line -match '^\s*CONFIG\.(PCW_[A-Za-z0-9_]+)\s+\{(.*)\}\s*\\?\s*$') {
        if ($Source.ContainsKey($Matches[1])) { $SourceDuplicates.Add($Matches[1]) }
        else { $Source.Add($Matches[1],$Matches[2]) }
    }
}

$FinalPart = $null
$FinalVlnv = $null
foreach ($Line in Get-Content -LiteralPath $FinalPath) {
    if ($Line -match '^PART=(.*)$') { $FinalPart = $Matches[1]; continue }
    if ($Line -match '^VLNV=(.*)$') { $FinalVlnv = $Matches[1]; continue }
    if ($Line -match '^CONFIG\.(PCW_[A-Za-z0-9_]+)=(.*)$') {
        if ($Final.ContainsKey($Matches[1])) { $FinalDuplicates.Add($Matches[1]) }
        else { $Final.Add($Matches[1],$Matches[2]) }
    }
}

$Missing = @($Source.Keys | Where-Object { -not $Final.ContainsKey($_) } | Sort-Object)
$Extra = @($Final.Keys | Where-Object { -not $Source.ContainsKey($_) } | Sort-Object)
$Different = @($Source.Keys | Where-Object { $Final.ContainsKey($_) -and $Source[$_] -cne $Final[$_] } | Sort-Object)
$PartMatch = -not [string]::IsNullOrEmpty($SourcePart) -and $SourcePart -ceq $FinalPart
$VlnvMatch = -not [string]::IsNullOrEmpty($SourceVlnv) -and $SourceVlnv -ceq $FinalVlnv
$Whitelist = @(
    'PCW_UIPARAM_DDR_MEMORY_TYPE','PCW_UIPARAM_DDR_BUS_WIDTH','PCW_UIPARAM_DDR_PARTNO',
    'PCW_UART1_PERIPHERAL_ENABLE','PCW_UART1_UART1_IO','PCW_FPGA_FCLK0_ENABLE',
    'PCW_EN_CLK0_PORT','PCW_EN_RST0_PORT','PCW_USE_M_AXI_GP0'
)
$WhitelistFailures = @($Whitelist | Where-Object {
    -not $Source.ContainsKey($_) -or -not $Final.ContainsKey($_) -or $Source[$_] -cne $Final[$_]
})
$Passed = $Source.Count -eq 803 -and $Final.Count -eq 803 -and
    $SourceDuplicates.Count -eq 0 -and $FinalDuplicates.Count -eq 0 -and
    $Missing.Count -eq 0 -and $Extra.Count -eq 0 -and $Different.Count -eq 0 -and
    $PartMatch -and $VlnvMatch -and $WhitelistFailures.Count -eq 0

$Lines = [System.Collections.Generic.List[string]]::new()
$Lines.Add("RUN_ID=$RunId")
$Lines.Add("SOURCE=$SourcePath")
$Lines.Add("FINAL=$FinalPath")
$Lines.Add("SOURCE_COUNT=$($Source.Count)")
$Lines.Add("FINAL_COUNT=$($Final.Count)")
$Lines.Add("SOURCE_DUPLICATE_COUNT=$($SourceDuplicates.Count)")
$Lines.Add("FINAL_DUPLICATE_COUNT=$($FinalDuplicates.Count)")
$Lines.Add("MISSING_COUNT=$($Missing.Count)")
$Lines.Add("EXTRA_COUNT=$($Extra.Count)")
$Lines.Add("DIFFERENT_COUNT=$($Different.Count)")
$Lines.Add("PART_SOURCE=$SourcePart")
$Lines.Add("PART_FINAL=$FinalPart")
$Lines.Add("PART_MATCH=$($PartMatch.ToString().ToUpperInvariant())")
$Lines.Add("VLNV_SOURCE=$SourceVlnv")
$Lines.Add("VLNV_FINAL=$FinalVlnv")
$Lines.Add("VLNV_MATCH=$($VlnvMatch.ToString().ToUpperInvariant())")
foreach ($Key in $Whitelist) {
    $KeyPass = $Source.ContainsKey($Key) -and $Final.ContainsKey($Key) -and $Source[$Key] -ceq $Final[$Key]
    $Lines.Add("WHITELIST_$Key=$($KeyPass.ToString().ToUpperInvariant())")
}
foreach ($Key in $SourceDuplicates) { $Lines.Add("SOURCE_DUPLICATE=$Key") }
foreach ($Key in $FinalDuplicates) { $Lines.Add("FINAL_DUPLICATE=$Key") }
foreach ($Key in $Missing) { $Lines.Add("MISSING=$Key") }
foreach ($Key in $Extra) { $Lines.Add("EXTRA=$Key") }
foreach ($Key in $Different) { $Lines.Add("DIFFERENT=$Key|SOURCE=$($Source[$Key])|FINAL=$($Final[$Key])") }
$Lines.Add("RESULT=$(if($Passed){'PASS'}else{'FAIL'})")
[System.IO.File]::WriteAllLines($EvidencePath,$Lines,[System.Text.UTF8Encoding]::new($false))

if (-not $Passed) {
    throw "PS7_PROPERTY_COMPARE_FAIL; evidence: $EvidencePath"
}
Write-Output "PS7_PROPERTY_COMPARE_PASS source=$($Source.Count) final=$($Final.Count)"
