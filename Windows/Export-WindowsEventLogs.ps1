param (
    [string]$EventLogPath,
    [string]$ArtifactPath
)

if (-not $EventLogPath -or -not $ArtifactPath) {
    Write-Warning "Both -EventLogPath and -ArtifactPath parameters are required."
    return
}

Write-Host "[*] Exporting all available Windows Event Logs..." -ForegroundColor Yellow

$eventLogs = Get-WinEvent -ListLog * | Where-Object { $_.IsEnabled -eq $true } | Sort-Object LogName
$exportedLogsList = @()

foreach ($log in $eventLogs) {
    $safeName = ($log.LogName -replace '[^\w\.-]', '_') + ".evtx"
    $evtxPath = Join-Path $EventLogPath $safeName
    try {
        wevtutil epl "$($log.LogName)" "$evtxPath"
        $exportedLogsList += $log.LogName
        Write-Host "  → Exported $($log.LogName)"
    } catch {
        Write-Warning "  ! Failed to export log: $($log.LogName): $_"
    }
}

$exportedLogsList | Out-File (Join-Path $ArtifactPath "exported_event_logs.txt") -Encoding UTF8
Write-Host "[*] Total logs exported: $($exportedLogsList.Count)"