param([string]$PortName='COM4',[int]$BaudRate=115200,[int]$TimeoutSeconds=300)
$ErrorActionPreference='Stop'
foreach($n in @('M2_RUN_ID','M2_LOG_ROOT')){if([string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($n))){throw "$n required"}}
$root=[IO.Path]::GetFullPath($env:M2_LOG_ROOT)
if(-not(Test-Path -LiteralPath (Join-Path $root '.m2_generated_directory'))){throw 'Unsafe M2 log root'}
$raw=Join-Path $root 'M2_BOARD_UART_raw.log'; $decoded=Join-Path $root 'M2_BOARD_UART_decoded.txt'; $ready=Join-Path $root '.capture_ready'
$serial=[IO.Ports.SerialPort]::new($PortName,$BaudRate,'None',8,'One');$serial.ReadTimeout=200
$opened=$false
try{
    for($try=1;$try -le 10 -and -not$opened;$try++){
        try{$serial.Open();$opened=$true}catch{if($try-eq10){throw};Start-Sleep -Seconds 1}
    }
    $serial.DiscardInBuffer(); Set-Content -LiteralPath $ready -Value "READY $PortName $BaudRate" -Encoding ascii
    $writer=[IO.StreamWriter]::new($raw,$false,[Text.UTF8Encoding]::new($false));$all=[Text.StringBuilder]::new();$terminal=$null
    try{
        $deadline=[DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
        while([DateTime]::UtcNow-lt$deadline){
            $chunk=$serial.ReadExisting();if($chunk.Length){$writer.Write($chunk);$writer.Flush();[void]$all.Append($chunk)
                if(-not$terminal-and($all.ToString()-match 'M2_BOARD_PASS|M2_BOARD_CORE_PASS|M2_BOARD_FAIL')){$terminal=[DateTime]::UtcNow.AddSeconds(3)}}
            if($terminal-and[DateTime]::UtcNow-ge$terminal){break};Start-Sleep -Milliseconds 25
        }
    }finally{$writer.Dispose()}
    [IO.File]::WriteAllText($decoded,$all.ToString(),[Text.UTF8Encoding]::new($false))
    if($all.Length-eq0){throw 'No UART bytes captured'}
}finally{if($serial.IsOpen){$serial.Close()};$serial.Dispose()}
Write-Output "M2_UART_CAPTURE_DONE $raw"
