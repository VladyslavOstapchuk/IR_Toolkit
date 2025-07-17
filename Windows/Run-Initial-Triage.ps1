# Have to store things somewhere, ideally whis is all launched from and recodred to your external media.

## Computer name as folder
$name = $env:computername
$domain = $env:USERDOMAIN
$datapath = "$name-$domain"
new-item -Name $datapath -Path . -ItemType directory

## Start the timer, and record your actions.
function captains_log($entry, $datapath){
    $datatime = Get-Date
    $timezone = (Get-TimeZone).DisplayName
    $startdate = "Captains Log Entry, Startdate: $datetime $timezone \n"
    $startdate | out-file -Append -FilePath ./$datapath/master-station-log.txt
    $entry | out-file -Append -FilePath ./$datapath/master-station-log.txt
    write-host "Captains log entry complete." -ForegroundColor Green
}

# creates master station log to record all your actions
get-date >> ./data/master-station-log.txt
Get-TimeZone >> ./$datapath/master-station-log.txt
Get-NetIPInterface >> ./$datapath/master-station-log.txt
Get-NetIPAddress >> ./$datapath/master-station-log.txt

# records all your activity
start-transcript -Path ./$datapath/powershelltranscript.txt -Append
psr
get-computerinfo
wmic OS get OSArchitecture

## Memory Dump - Do a quick memory pull
./winmem_mini_x64_rc2.exe $datapath/$computername-memorydump.dmp
captains_log "Took full memory image." $datapath

# ## Get file hash & Time Stamp of Ransome note.
# # captains_log "Desktop has ransome note file, grabbing properties and hash as potential IOS" $datapath
# $note_file_details = get-itemproperty -Path c:\ransom.txt; $note_file_details
# $note_file_details | out-file -FilePath $datapath/IOC-ransom-note.txt -Append
# $filehash = get-filehash -Algorithm md5 -Path c:\ransom.txt; $filehash
# $filehash | out-file =FilePath $datapath/IOC-ransom-note.txt Append
# ### Take guess here to scope and look for this file name/hash throughout the file system.
# get-ChildItem -recurse c:\ -Filter *ransom* # this version hits the user folder
# captains_log "IOC = Found ransom notes in all affected directories with the same name and hash only in c:\Users"

#Logs Check
get-winevent -LogName security

# Volume shadow copy check
vssadmin list shadows

## Dump network
## net connections but then use tcpview and portmon to porperly catch beaconing
captains_log "Running network inspecion to look for expected network beaconing behaviour." $datapath
$netConn = Get-NetTCPConnection; $netConn
netstat -anob
$netConn | Export-Clixml -Path $datapath/netconn.xml
$netConn | Out-File -FilePath $datapath/netconn.txt
### May or may not catch connections information
## tcpview & portmon
./tcpvcon4.exe -a /accepteula


# Identify network activity related to the suspicious domain/ip & find the process related to this communication
$procs = Get-Process; $procs # find porcess name to use as IOC
$procs | Out-File -Path $datapath/processes.txt
# WMIC get specific process information based on PID found in get-process info.
wmic process list full /format:htable >> $datapath/processes.html
./processexp64.exe -accepteula
# Procexp process explorer to inspect this process and understand its tcp activity!

# Module: Host Collection
## Now you have more time to collect a Triage Image --> this is not the full disk image
systeminfo

## DNS Cache
$dnsCache = Get-DnsClientCache
$dnsCache
$dnsCache | Export-Clixml -Path $datapath/dnscache.xml
$dnsCache | Out-File $datapath/dnscache.txt

## ARP Cache
$arpCache = Get-NetNeighbor | select *
$arpCache
$arpCache | Export-Clixml -Path $datapath/arpcache.xml
$arpCache | Out-File $datapath/arpcache.txt

## Routing profile
$routeTable = Get-NetRoute
$routeTable
$routeTable | Export-Clixml -Path $datapath/routetable.xml
$routeTable | Out-File $datapath/routetable.txt

# Firewall rule
netsh advfirewall firewall show rule name=all >> $datapath/firewallrules.txt

# Users
net user
lusrmgr
net local group administrators
# For domain computers only
net group administrators
./PsLoggedon64
./loggedonsessions

# get-adusers, net shares
net use

# services
cmd /c sc query
wmic service list config

# autoruns

./autorunsc64.exe

# scheduled tasks
schtasks

# disk information
./diskmon.exe
./volumeid64.exe
./ntfsinfo.exe
./DiskView.exe

# additional process info
./listdll.exe
./handle.exe

# event logs 
wevtutil qe security /f:text

# logs 
New-Item -type Directory winevent_logs

Copy-Item -Recurse -Path C:\Windows\System32\Winevt\Logs\ -Destination ./winevent_logs
Copy-Item -Recurse -Path C:\Windows\System32\LogFiles\ -Destination ./winevent_logs

# full disk image
## Live boot and use dd

