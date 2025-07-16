# ======================== DFIR-Collector.ps1 ========================
# Digital Forensics and Incident Response (DFIR) Artifact Collection Script

$timestamp = Get-Date -Format "yyyy-MM-dd_HH-mm-ss"
$dfirProfilePath = ".\PS-DFIR-Profile.ps1"
$psProfilePath = $PROFILE
$psProfileBackup = "$psProfilePath.bak_$timestamp"

# --- Create Artifact Folder Structure ---
$artifactRoot   = ".\Artifacts"
$artifactPath   = Join-Path $artifactRoot "Run_$timestamp"
$logPath        = Join-Path $artifactPath "ScriptExecutionLogs"
$eventLogPath   = Join-Path $artifactPath "EventLogs"

New-Item -ItemType Directory -Path $artifactPath, $logPath, $eventLogPath -Force | Out-Null

# --- Backup and Apply Temporary PowerShell Profile ---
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

# --- Start Transcript Logging ---
Start-Transcript -Path (Join-Path $logPath "dfir-session.log") -Append

# ========================= SYSTEM INFO ==============================

# --- Timestamp and PowerShell Version ---
Write-Host "[*] Collecting timestamp and PowerShell version..." -ForegroundColor Yellow
Get-Date | Tee-Object -FilePath (Join-Path $artifactPath "timestamp.txt")
$PSVersionTable | Out-File (Join-Path $artifactPath "powershell-version.txt")

# --- OS Information ---
Write-Host "[*] Collecting system information using systeminfo.exe..." -ForegroundColor Yellow
systeminfo.exe | Out-File (Join-Path $artifactPath "os_info.txt")

# --- Network Configuration ---
Write-Host "[*] Collecting network configuration..." -ForegroundColor Yellow
Get-CimInstance win32_networkadapterconfiguration -Filter "IPEnabled=TRUE" | 
    Format-Table DNSHostname, IPAddress, MACAddress | 
    Out-File (Join-Path $artifactPath "network_info.txt")

# --- Timezone Settings ---
Write-Host "[*] Collecting timezone settings..." -ForegroundColor Yellow
Get-TimeZone | Out-File (Join-Path $artifactPath "timezone_info.txt")

# --- Environment Variables ---
Write-Host "[*] Collecting environment variables..." -ForegroundColor Yellow
cmd.exe /c set | Out-File (Join-Path $artifactPath "env_vars.txt")

# --- PowerShell Modules (Loaded & Installed) ---
Write-Host "[*] Recording loaded PowerShell modules..." -ForegroundColor Yellow
Get-Module | Select ModuleType, Version, Name | Tee-Object -FilePath (Join-Path $artifactPath "ps-modules-loaded.txt")

Write-Host "[*] Recording all installed PowerShell modules..." -ForegroundColor Yellow
Get-Module -ListAvailable | Select ModuleType, Version, Name | Tee-Object -FilePath (Join-Path $artifactPath "ps-modules-installed.txt")

# ========================= FILE SYSTEM ==============================

# --- Temporary Files for All Users ---
Write-Host "[*] Collecting temp files for all users..." -ForegroundColor Yellow
Get-ChildItem -Path "C:\Users" -Force | Where-Object { $_.PSIsContainer } | ForEach-Object {
    Get-ChildItem -Path "$($_.FullName)\AppData\Local\Temp" -Recurse -Force -ErrorAction SilentlyContinue |
    Select-Object @{Name='User';Expression={$_.FullName.Split('\')[2]}}, FullName, Name, Extension
} | Format-Table -AutoSize | Tee-Object -FilePath (Join-Path $artifactPath "temp_files.txt")

# --- Volume Information ---
Write-Host "[*] Collecting volume information..." -ForegroundColor Yellow
Get-CimInstance -ClassName Win32_Volume |
    Format-Table -AutoSize DriveLetter, Label, FileSystem, Capacity, FreeSpace |
    Tee-Object -FilePath (Join-Path $artifactPath "disk_volumes.txt")

# ========================= USERS ====================================

# --- Local Users and Groups ---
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

# --- Logged-On Sessions ---
Write-Host "[*] Collecting logged-on sessions..." -ForegroundColor Yellow
.\PsLoggedon64.exe -accepteula | Tee-Object -FilePath (Join-Path $artifactPath "sessions.txt")

# --- Group Policy Report (RSOP) ---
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

# ========================= NETWORK ==================================

# --- TCP Connections ---
Write-Host "[*] Collecting TCP network connections..." -ForegroundColor Yellow
Get-NetTCPConnection | Select-Object Local*, Remote*, State, OwningProcess,
    @{n="ProcName";e={(Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue).ProcessName}},
    @{n="ProcPath";e={(Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue).Path}} |
    Sort-Object State | Format-Table -AutoSize |
    Tee-Object -FilePath (Join-Path $artifactPath "tcp_connections.txt")

# --- UDP Connections ---
Write-Host "[*] Collecting UDP network connections..." -ForegroundColor Yellow
Get-NetUDPEndpoint | 
    Select-Object Local*, Remote*, CreationTime, OwningProcess,
        @{n="ProcName";e={(Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue).ProcessName}},
        @{n="ProcPath";e={(Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue).Path}} |
    Sort-Object LocalPort | Format-Table -AutoSize |
    Tee-Object -FilePath (Join-Path $artifactPath "udp_connections.txt")

# --- Network Shares ---
Get-CimInstance -Class Win32_Share | Tee-Object -FilePath (Join-Path $artifactPath "network_shares.txt")

# --- Firewall Configuration ---
Get-NetFirewallProfile | Format-Table Name, Enabled, DefaultInboundAction, DefaultOutboundAction |
    Tee-Object -FilePath (Join-Path $artifactPath "firewall_profiles.txt")

Write-Host "[*] Exporting detailed firewall rules..." -ForegroundColor Yellow
.\fw-summary.ps1 | Tee-Object -FilePath (Join-Path $artifactPath "fw-rules.txt")

# ========================= STARTUP ==================================

# --- Registry Run Keys ---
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

# --- Scheduled Tasks ---
Write-Host "[*] Collecting scheduled tasks..." -ForegroundColor Yellow
$tasks = Get-CimInstance -Namespace "Root/Microsoft/Windows/TaskScheduler" -ClassName MSFT_ScheduledTask
if ($tasks.Count -gt 0) {
    $results = @()
    foreach ($task in $tasks) {
        foreach ($action in $task.Actions) {
            if ($action.PSObject.TypeNames[0] -eq 'Microsoft.Management.Infrastructure.CimInstance#Root/Microsoft/Windows/TaskScheduler/MSFT_TaskExecAction') {
                $results += [PSCustomObject]@{
                    TaskPath = $task.TaskPath.Substring(0, [Math]::Min(50, $task.TaskPath.Length))
                    TaskName = $task.TaskName.Substring(0, [Math]::Min(50, $task.TaskName.Length))
                    State    = $task.State
                    Author   = $task.Principal.UserId
                    Execute  = $action.Execute
                }
            }
        }
    }
    $results | Format-Table -AutoSize | Tee-Object -FilePath (Join-Path $artifactPath "scheduled_tasks.txt")
}

# --- Startup Commands ---
Get-CimInstance Win32_StartupCommand |
    Select-Object Name, Command, Location, User |
    Format-List | Tee-Object -FilePath (Join-Path $artifactPath "startup_cmds.txt")

# --- Autoruns (Boot & Logon) ---
Write-Host "[*] Collecting autoruns and startup entries..." -ForegroundColor Yellow
.\autorunsc64.exe -a b * -h -accepteula | Tee-Object -FilePath (Join-Path $artifactPath "boot_autoruns.txt")
.\autorunsc64.exe -a l * -h -accepteula | Tee-Object -FilePath (Join-Path $artifactPath "logon_autoruns.txt")

# ========================= SERVICES & PROCESSES =====================

# --- Running Services ---
Write-Host "[*] Collecting service information..." -ForegroundColor Yellow
"Running Services:" | Out-File (Join-Path $artifactPath "services_running.txt")
Get-CimInstance -ClassName Win32_Service | Where-Object { $_.State -eq "Running" } |
    Select-Object Name, DisplayName, State, StartMode, PathName, ProcessId |
    Format-Table -AutoSize | Out-File -Append (Join-Path $artifactPath "services_running.txt")

# --- Idle (Non-Running) Services ---
"Non-Running Services:" | Out-File (Join-Path $artifactPath "services_idle.txt")
Get-CimInstance -ClassName Win32_Service | Where-Object { $_.State -ne "Running" } |
    Select-Object @{Name='Name'; Expression={if ($_.Name.Length -gt 22) { "$($_.Name.Substring(0,19))..." } else { $_.Name }}},
                  @{Name='DisplayName'; Expression={if ($_.DisplayName.Length -gt 45) { "$($_.DisplayName.Substring(0,42))..." } else { $_.DisplayName }}},
                  State, StartMode, PathName, ProcessId |
    Format-Table -AutoSize | Out-File -Append (Join-Path $artifactPath "services_idle.txt")

# --- Running Processes ---
Write-Host "[*] Collecting process list..." -ForegroundColor Yellow
Get-WmiObject -Class Win32_Process | ForEach-Object {
    $owner = $null
    try {
        $owner = $_.GetOwner()
    } catch {
        $owner = @{ User = "N/A" }
    }
    [PSCustomObject]@{
        Name        = $_.Name
        PID         = $_.ProcessId
        P_PID       = $_.ParentProcessId
        User        = "$($owner.User)"
        CommandLine = if ($_.CommandLine.Length -le 60) { $_.CommandLine } else { $_.CommandLine.Substring(0, 60) + "..." }
        Path        = $_.Path
    }
} | Format-Table -AutoSize | Tee-Object -FilePath (Join-Path $artifactPath "process_summary.txt")

# ========================= OTHER ====================================

# --- Registry Hives ---
Write-Host "[*] Exporting registry hives..." -ForegroundColor Yellow
reg export HKLM\SYSTEM (Join-Path $artifactPath "system.reg") /y
reg export HKLM\SOFTWARE (Join-Path $artifactPath "software.reg") /y
reg export HKCU\Software (Join-Path $artifactPath "user_software.reg") /y

# --- Windows Event Logs ---
Write-Host "[*] Exporting all available Windows Event Logs..." -ForegroundColor Yellow
$eventLogs = Get-WinEvent -ListLog * | Where-Object { $_.IsEnabled -eq $true } | Sort-Object LogName
$exportedLogsList = @()
foreach ($log in $eventLogs) {
    $safeName = ($log.LogName -replace '[^\w\.-]', '_') + ".evtx"
    $evtxPath = Join-Path $eventLogPath $safeName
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

# ========================= CLEANUP ==================================

# --- Restore PowerShell Profile ---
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
Write-Host "    → Event Logs: $eventLogPath" -ForegroundColor DarkGray
