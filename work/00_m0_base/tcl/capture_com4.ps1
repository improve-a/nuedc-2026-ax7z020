param(
    [string]$PortName = 'COM4',
    [int]$BaudRate = 115200,
    [int]$DurationSeconds = 30
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($env:M0_RUN_ID)) {
    throw 'M0_RUN_ID is required'
}

$m0Root = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$logRoot = [System.IO.Path]::GetFullPath((Join-Path $m0Root "reports\logs\generated\$($env:M0_RUN_ID)"))
$marker = Join-Path $logRoot '.m0_generated_directory'
if (-not $logRoot.StartsWith($m0Root, [System.StringComparison]::OrdinalIgnoreCase) -or
    -not (Test-Path -LiteralPath $marker)) {
    throw "Unsafe or missing M0 log directory: $logRoot"
}

$logPath = Join-Path $logRoot 'phase_f_com4_raw.log'
$serial = [System.IO.Ports.SerialPort]::new($PortName, $BaudRate, 'None', 8, 'One')
$serial.ReadTimeout = 200
$serial.NewLine = "`n"
$writer = [System.IO.StreamWriter]::new($logPath, $false, [System.Text.UTF8Encoding]::new($false))
try {
    $serial.Open()
    $deadline = [DateTime]::UtcNow.AddSeconds($DurationSeconds)
    while ([DateTime]::UtcNow -lt $deadline) {
        $chunk = $serial.ReadExisting()
        if ($chunk.Length -gt 0) {
            $writer.Write($chunk)
            $writer.Flush()
        }
        Start-Sleep -Milliseconds 50
    }
}
finally {
    if ($serial.IsOpen) { $serial.Close() }
    $serial.Dispose()
    $writer.Dispose()
}

Write-Output "COM4_CAPTURE_DONE $logPath"
