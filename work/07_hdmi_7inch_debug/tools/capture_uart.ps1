param(
    [Parameter(Mandatory=$true)][string]$Port,
    [Parameter(Mandatory=$true)][string]$OutputPath,
    [Parameter(Mandatory=$true)][string]$ReadyPath,
    [int]$Seconds = 30
)

$serial = [System.IO.Ports.SerialPort]::new($Port, 115200, 'None', 8, 'One')
$serial.ReadTimeout = 200
$writer = $null
try {
    $serial.Open()
    $writer = [System.IO.StreamWriter]::new($OutputPath, $false, [System.Text.UTF8Encoding]::new($false))
    $writer.AutoFlush = $true
    $writer.WriteLine("UART_CAPTURE_START utc=$([DateTime]::UtcNow.ToString('o')) port=$Port baud=115200")
    [System.IO.File]::WriteAllText($ReadyPath, [DateTime]::UtcNow.ToString('o'))
    $deadline = [DateTime]::UtcNow.AddSeconds($Seconds)
    while ([DateTime]::UtcNow -lt $deadline) {
        $chunk = $serial.ReadExisting()
        if ($chunk.Length -gt 0) {
            $writer.Write($chunk)
        }
        Start-Sleep -Milliseconds 20
    }
    $writer.WriteLine()
    $writer.WriteLine("UART_CAPTURE_END utc=$([DateTime]::UtcNow.ToString('o'))")
} finally {
    if ($null -ne $writer) { $writer.Dispose() }
    if ($serial.IsOpen) { $serial.Close() }
    $serial.Dispose()
}
