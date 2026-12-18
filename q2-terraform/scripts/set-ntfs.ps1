#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'
$path = 'C:\LabData'
New-Item -ItemType Directory -Path $path -Force | Out-Null

# Remove inherited permissions (C:\ gives every user Modify), then grant only what the task asks.
# *S-1-5-18 = SYSTEM, *S-1-5-32-544 = Administrators. OI/CI = applies to files and subfolders.
icacls $path /inheritance:r /grant:r `
    '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' `
    'AdminUser:(OI)(CI)F' 'PowerUsersLab:(OI)(CI)M' 'StandardUser:(OI)(CI)RX'
if ($LASTEXITCODE -ne 0) { throw "icacls failed with code $LASTEXITCODE" }

if (-not (Test-Path "$path\welcome.txt")) { 'LabData seed file' | Set-Content "$path\welcome.txt" }

# Share it so Members 1, 3 and 4 can test from their own laptops
if (-not (Get-SmbShare -Name LabData -ErrorAction SilentlyContinue)) {
    New-SmbShare -Name LabData -Path $path -FullAccess 'AdminUser' -ChangeAccess 'PowerUsersLab' -ReadAccess 'StandardUser' | Out-Null
}
if (-not (Get-NetFirewallRule -Name 'CyberOps-SMB' -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -Name 'CyberOps-SMB' -DisplayName 'CyberOps SMB 445' -Direction Inbound `
        -Protocol TCP -LocalPort 445 -Action Allow -RemoteAddress LocalSubnet | Out-Null
}
icacls $path
