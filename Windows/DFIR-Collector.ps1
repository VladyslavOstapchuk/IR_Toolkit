# ======================== DFIR-Collector.ps1 ========================
# DFIR Collection Script with Folder Structure for Artifacts

$timestamp = Get-Date -Format "yyyy-MM-dd_HH-mm-ss"
$dfirProfilePath = ".\PS-DFIR-Profile.ps1"
$psProfilePath = $PROFILE
$psProfileBackup = "$psProfilePath.bak_$timestamp"

# === Create Folder Structure ===
$artifactRoot = ".\Artifacts"
$artifactPath = Join-Path $artifactRoot "Run_$timestamp"
$logPath = Join-Path $artifactPath "Logs"

New-Item -ItemType Directory -Path $artifactPath, $logPath -Force | Out-Null

# === Backup and Set Temporary DFIR Profile ===
Write-Host "[+] Backing up and applying temporary DFIR profile..." -ForegroundColor Cyan
$profileDir = Split-Path $psProfilePath
if (!(Test-Path $profileDir)) {
    New-Item -Path $profileDir -ItemType Directory -Force | Out-Null
}

if (Test-Path $psProfilePath) {
    Copy-Item -Path $psProfilePath -Destination $psProfileBackup -Force
    Write-Host "  → Original profile backed up to: $psProfileBackup"
    Get-Content $psProfilePath | Out-File (Join-Path $artifactPath "ps-profile-content.txt")
} else {
    "[Empty PowerShell Profile]" | Out-File (Join-Path $artifactPath "ps-profile-content.txt")
    Write-Host "  → No existing profile found at: $psProfilePath"
}

Copy-Item -Path $dfirProfilePath -Destination $psProfilePath -Force
Copy-Item -Path $dfirProfilePath -Destination (Join-Path $artifactPath "dfir-profile.ps1") -Force
Write-Host "  → DFIR profile applied: $psProfilePath" -ForegroundColor Red

# === Start Logging Session ===
Start-Transcript -Path (Join-Path $logPath "dfir-session.log") -Append

# ========================= DFIR Data Collection =========================

Write-Host "`n[+] Starting DFIR collection..." -ForegroundColor Green

Write-Host "[*] Collecting timestamp and PowerShell version..." -ForegroundColor Yellow
Get-Date | Tee-Object -FilePath (Join-Path $artifactPath "timestamp.txt")
$PSVersionTable | Out-File (Join-Path $artifactPath "powershell-version.txt")

Write-Host "[*] Collecting system information using systeminfo.exe..." -ForegroundColor Yellow
systeminfo.exe | Out-File (Join-Path $artifactPath "os_info.txt")

Write-Host "[*] Collecting network configuration..." -ForegroundColor Yellow
Get-CimInstance win32_networkadapterconfiguration -Filter IPEnabled=TRUE | 
    Format-Table DNSHostname, IPAddress, MACAddress | 
    Out-File (Join-Path $artifactPath "network_info.txt")

Write-Host "[*] Collecting timezone settings..." -ForegroundColor Yellow
Get-TimeZone | Out-File (Join-Path $artifactPath "timezone_info.txt")

Write-Host "[*] Collecting environment variables..." -ForegroundColor Yellow
cmd.exe /c set | Out-File (Join-Path $artifactPath "env_vars.txt")

Write-Host "[*] Recording loaded PowerShell modules..." -ForegroundColor Yellow
Get-Module | Select ModuleType, Version, Name | Tee-Object -FilePath (Join-Path $artifactPath "ps-modules-loaded.txt")

Write-Host "[*] Recording all installed PowerShell modules..." -ForegroundColor Yellow
Get-Module -ListAvailable | Select ModuleType, Version, Name | Tee-Object -FilePath (Join-Path $artifactPath "ps-modules-installed.txt")

Write-Host "[*] Generating Group Policy report..." -ForegroundColor Yellow
$gpReport = Join-Path $artifactPath "RSOPReport.html"
if (Get-Command Get-GPResultantSetOfPolicy -ErrorAction SilentlyContinue) {
    Try {
        Get-GPResultantSetOfPolicy -ReportType HTML -Path $gpReport
    } Catch {
        Write-Warning "Error generating Group Policy Report: $_" | Out-File -Append (Join-Path $logPath "warnings.log")
    }
} else {
    Write-Warning "Get-GPResultantSetOfPolicy cmdlet not found." | Out-File -Append (Join-Path $logPath "warnings.log")
}

Write-Host "[*] Collecting local users and group memberships..." -ForegroundColor Yellow
Try {
    Get-LocalUser | Tee-Object -FilePath (Join-Path $artifactPath "local_users.txt")
    Get-LocalGroup | ForEach-Object {
        $members = Get-LocalGroupMember -Group $_.Name
        if ($members) {
            Write-Output "`nGroup: $($_.Name)"
            $members | ForEach-Object { Write-Output "`tMember: $($_.Name)" }
        }
    } | Tee-Object -FilePath (Join-Path $artifactPath "group_members.txt")
} Catch {
    Write-Warning "Error retrieving users or groups: $_" | Out-File -Append (Join-Path $logPath "warnings.log")
}

Write-Host "[*] Collecting logged-on sessions..." -ForegroundColor Yellow
.\PsLoggedon64.exe -accepteula | Tee-Object -FilePath (Join-Path $artifactPath "sessions.txt")

Write-Host "[*] Collecting TCP network connections..." -ForegroundColor Yellow
Get-NetTCPConnection | Select-Object Local*, Remote*, State, OwningProcess,
    @{n="ProcName";e={(Get-Process -Id $_.OwningProcess).ProcessName}},
    @{n="ProcPath";e={(Get-Process -Id $_.OwningProcess).Path}} |
    Sort-Object State | Format-Table -AutoSize |
    Tee-Object -FilePath (Join-Path $artifactPath "tcp_connections.txt")

Write-Host "[*] Collecting UDP network connections..." -ForegroundColor Yellow
Get-NetUDPEndpoint | 
    Select-Object Local*, Remote*, CreationTime, OwningProcess,
        @{n="ProcName";e={(Get-Process -Id $_.OwningProcess).ProcessName}},
        @{n="ProcPath";e={(Get-Process -Id $_.OwningProcess).Path}} |
    Sort-Object LocalPort | Format-Table -AutoSize |
    Tee-Object -FilePath (Join-Path $artifactPath "udp_connections.txt")

Get-CimInstance -Class Win32_Share | Tee-Object -FilePath (Join-Path $artifactPath "network_shares.txt")

Get-NetFirewallProfile | Format-Table Name, Enabled, DefaultInboundAction, DefaultOutboundAction |
    Tee-Object -FilePath (Join-Path $artifactPath "firewall_profiles.txt")

Write-Host "[*] Exporting detailed firewall rules..." -ForegroundColor Yellow
.\fw-summary.ps1 | Tee-Object -FilePath (Join-Path $artifactPath "fw-rules.txt")

Write-Host "[*] Exporting startup registry keys..." -ForegroundColor Yellow
$winlogonPath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"
"Userinit: $((Get-ItemProperty -Path $winlogonPath -Name 'Userinit').Userinit)" | Out-File (Join-Path $artifactPath "reg-logon.txt")
"Shell: $((Get-ItemProperty -Path $winlogonPath -Name 'Shell').Shell)" | Out-File -Append (Join-Path $artifactPath "reg-logon.txt")

$paths = @(
    "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run",
    "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce",
    "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run",
    "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce"
)
$paths | ForEach-Object {
    "`n--- $_ ---" | Out-File -Append (Join-Path $artifactPath "reg-runkeys.txt")
    Get-ItemProperty -Path $_ | ForEach-Object {
        $_.PSObject.Properties | Where-Object { $_.Name -notmatch '^PS' } | ForEach-Object {
            "$($_.Name) = $($_.Value)" | Out-File -Append (Join-Path $artifactPath "reg-runkeys.txt")
        }
    }
}

# === Exporting All Windows Event Logs ===
Write-Host "[*] Exporting all available Windows Event Logs..." -ForegroundColor Yellow

$eventLogs = Get-WinEvent -ListLog * | Where-Object { $_.IsEnabled -eq $true } | Sort-Object LogName
$exportedLogsList = @()

foreach ($log in $eventLogs) {
    $safeName = ($log.LogName -replace '[^\w\.-]', '_') + ".evtx"
    $evtxPath = Join-Path $artifactPath $safeName
    try {
        wevtutil epl "$($log.LogName)" "$evtxPath"
        $exportedLogsList += $log.LogName
        Write-Host "  → Exported $($log.LogName)"
    } catch {
        Write-Warning "  ! Failed to export log: $($log.LogName): $_"
    }
}

$exportedLogsList | Out-File (Join-Path $artifactPath "exported_event_logs.txt") -Encoding UTF8
Write-Host "[*] Total logs exported: $($exportedLogsList.Count)"

# ======================= Cleanup =======================
Write-Host "`n[+] Restoring original PowerShell profile..." -ForegroundColor Cyan
if (Test-Path $psProfileBackup) {
    Move-Item -Path $psProfileBackup -Destination $psProfilePath -Force
    Write-Host "  → Original profile restored."
} else {
    Remove-Item $psProfilePath -Force -ErrorAction SilentlyContinue
    Write-Host "  → Temporary profile removed; no original existed."
}

Stop-Transcript
Write-Host "`n[+] DFIR data collection complete."
Write-Host "    → Results saved in: $artifactPath" -ForegroundColor Green
Write-Host "    → Logs: $logPath" -ForegroundColor DarkGray
