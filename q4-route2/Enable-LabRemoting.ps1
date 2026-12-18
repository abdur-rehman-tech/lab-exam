#Requires -RunAsAdministrator
# Run on ALL 4 laptops so Member 4 can manage them. Undo after the exam with Cleanup-Lab.ps1.
$ErrorActionPreference = 'Stop'
$dir = 'C:\ProgramData\CyberOps'
$key = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
New-Item -ItemType Directory $dir -Force | Out-Null

$before = @{ StartType    = (Get-Service WinRM).StartType.ToString()
             Running      = (Get-Service WinRM).Status -eq 'Running'
             TokenPolicy  = (Get-ItemProperty $key).LocalAccountTokenFilterPolicy
             TrustedHosts = '' }
Enable-PSRemoting -Force -SkipNetworkProfileCheck | Out-Null
$before.TrustedHosts = (Get-Item WSMan:\localhost\Client\TrustedHosts).Value
if (-not (Test-Path "$dir\remoting-before.json")) { $before | ConvertTo-Json | Set-Content "$dir\remoting-before.json" }

Set-Item WSMan:\localhost\Client\TrustedHosts -Value '192.168.88.10,192.168.88.11,192.168.88.12,192.168.88.13' -Force
Set-ItemProperty $key -Name LocalAccountTokenFilterPolicy -Value 1 -Type DWord

if (-not (Get-NetFirewallRule -Name 'CyberOps-Ping' -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -Name 'CyberOps-Ping' -DisplayName 'CyberOps Ping' -Direction Inbound -Protocol ICMPv4 -IcmpType 8 -Action Allow -RemoteAddress LocalSubnet | Out-Null
}
Write-Host "$env:COMPUTERNAME ready. WinRM: $((Get-Service WinRM).Status)" -ForegroundColor Green
