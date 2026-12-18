#Requires -RunAsAdministrator
# Archives IIS configuration + web files into C:\Backups
$ErrorActionPreference = 'Stop'
$dest  = 'C:\Backups'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$stage = Join-Path $env:TEMP "iis-$stamp"
$zip   = Join-Path $dest "iis-backup-$stamp.zip"

New-Item -ItemType Directory -Path $dest, "$stage\config", "$stage\wwwroot" -Force | Out-Null
Copy-Item "$env:windir\System32\inetsrv\config\*.config" "$stage\config"
Copy-Item 'C:\inetpub\wwwroot\*' "$stage\wwwroot" -Recurse
Compress-Archive -Path "$stage\*" -DestinationPath $zip
Remove-Item $stage -Recurse -Force

Write-Host "Backup created: $zip"
Get-ChildItem $dest -Filter 'iis-backup-*.zip' | Select-Object Name, Length, LastWriteTime | Format-Table -AutoSize
