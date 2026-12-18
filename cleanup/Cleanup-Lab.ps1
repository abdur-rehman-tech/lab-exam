#Requires -RunAsAdministrator
# Run on EVERY laptop after marking. Removes the agent, lab accounts, remoting and firewall rules, and restores the old policy.
$dir = 'C:\ProgramData\CyberOps'
Unregister-ScheduledTask -TaskName 'CyberOps-PolicyAgent' -Confirm:$false -ErrorAction SilentlyContinue

Get-SmbShare LabData -ErrorAction SilentlyContinue | Remove-SmbShare -Force
Get-LocalUser  | Where-Object Description -eq 'CyberOps lab account' | ForEach-Object { Remove-LocalUser  $_; "Removed user $($_.Name)" }
Get-LocalGroup | Where-Object Description -eq 'CyberOps lab account' | ForEach-Object { Remove-LocalGroup $_; "Removed group $($_.Name)" }
Remove-NetFirewallRule -Name 'CyberOps-*' -ErrorAction SilentlyContinue

if (Test-Path "$dir\original-policy.inf") {
    secedit /configure /db "$dir\restore.sdb" /cfg "$dir\original-policy.inf" /areas SECURITYPOLICY | Out-Null
    "Password policy restore exit code: $LASTEXITCODE"
}
$old = Get-Content "$dir\original-wallpaper.txt" -ErrorAction SilentlyContinue
if ($old -and (Test-Path $old)) {
    Add-Type 'using System.Runtime.InteropServices; public class WallR { [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern bool SystemParametersInfo(int a, int b, string c, int d); }'
    [void][WallR]::SystemParametersInfo(20, 0, $old, 3)
}
if (Test-Path "$dir\remoting-before.json") {
    $b = Get-Content "$dir\remoting-before.json" -Raw | ConvertFrom-Json
    $key = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
    Set-Item WSMan:\localhost\Client\TrustedHosts -Value "$($b.TrustedHosts)" -Force
    if ($null -eq $b.TokenPolicy) { Remove-ItemProperty $key LocalAccountTokenFilterPolicy -ErrorAction SilentlyContinue }
    else { Set-ItemProperty $key LocalAccountTokenFilterPolicy $b.TokenPolicy }
    if (-not $b.Running) { Disable-PSRemoting -Force -WarningAction SilentlyContinue; Stop-Service WinRM }
    Set-Service WinRM -StartupType $b.StartType
}
Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue
'Cleanup done. C:\LabData, C:\Backups and IIS were left in place; remove them yourself if not needed.'
