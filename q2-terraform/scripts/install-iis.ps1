#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'

$busy = Get-NetTCPConnection -LocalPort 80 -State Listen -ErrorAction SilentlyContinue | Where-Object OwningProcess -ne 4
if ($busy) {
    $p = (Get-Process -Id $busy[0].OwningProcess).ProcessName
    throw "Port 80 is already used by '$p' (XAMPP/Apache/Skype?). Stop it and run terraform apply again."
}

if (Get-Command Install-WindowsFeature -ErrorAction SilentlyContinue) {
    Install-WindowsFeature -Name Web-Server -IncludeManagementTools | Out-Null        # Windows Server
} else {
    $features = 'IIS-WebServerRole','IIS-WebServer','IIS-CommonHttpFeatures','IIS-DefaultDocument',
                'IIS-StaticContent','IIS-HttpErrors','IIS-ManagementConsole'
    $have     = (Get-WindowsOptionalFeature -Online).FeatureName          # Windows Home lacks a few of these
    $features = @($features | Where-Object { $_ -in $have })
    Enable-WindowsOptionalFeature -Online -FeatureName $features -All -NoRestart | Out-Null   # Windows 10/11
}

Set-Service W3SVC -StartupType Automatic
Start-Service W3SVC

if (-not (Get-NetFirewallRule -Name 'CyberOps-HTTP' -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -Name 'CyberOps-HTTP' -DisplayName 'CyberOps HTTP 80' -Direction Inbound `
        -Protocol TCP -LocalPort 80 -Action Allow -RemoteAddress LocalSubnet | Out-Null
}
Write-Host "IIS installed. W3SVC status: $((Get-Service W3SVC).Status)"
