# PS-DFIR-Profile.ps1
Set-PSReadlineOption -HistorySaveStyle SaveNothing
Remove-Item (Get-PSReadlineOption).HistorySavePath -ErrorAction SilentlyContinue
Write-Host "DFIR Profile Activated" -ForegroundColor Red
