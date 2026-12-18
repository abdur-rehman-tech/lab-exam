#Requires -RunAsAdministrator
# Central policy script. The client agent downloads this from GitHub and runs it locally.
param([Parameter(Mandatory)][string]$BaseUrl)     # .../main/q3-route1

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$home_ = 'C:\ProgramData\CyberOps'
$log   = "$home_\policy.log"
function Log($m) { $l = "{0}  {1}  {2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $env:COMPUTERNAME, $m; Add-Content $log $l; Write-Host $l }

$policy = Invoke-RestMethod "$BaseUrl/policy.json?t=$([DateTime]::UtcNow.Ticks)" -Headers @{ 'Cache-Control' = 'no-cache' }
Log "Policy version $($policy.version) fetched"

# (a) Corporate wallpaper
$file    = Join-Path $home_ (Split-Path $policy.wallpaper -Leaf)
$current = (Get-ItemProperty 'HKCU:\Control Panel\Desktop').WallPaper
if ($current -ne $file -or -not (Test-Path $file)) {
    Invoke-WebRequest "$BaseUrl/$($policy.wallpaper)" -OutFile $file -UseBasicParsing
    Set-ItemProperty 'HKCU:\Control Panel\Desktop' -Name WallpaperStyle -Value '10'
    Set-ItemProperty 'HKCU:\Control Panel\Desktop' -Name TileWallpaper  -Value '0'
    Add-Type 'using System.Runtime.InteropServices; public class Wall { [DllImport("user32.dll", CharSet=CharSet.Unicode, SetLastError=true)] public static extern bool SystemParametersInfo(int a, int b, string c, int d); }'
    if (-not [Wall]::SystemParametersInfo(20, 0, $file, 3)) { throw 'Windows refused the wallpaper change' }
    Log "Wallpaper set: $file"
}

# (b) Local user + groups. The password is NOT on GitHub: it was typed on this laptop during agent install.
if (-not (Get-LocalUser -Name $policy.localUser -ErrorAction SilentlyContinue)) {
    $pw = Import-Clixml "$home_\labadmin.xml"
    New-LocalUser -Name $policy.localUser -Password $pw -Description 'CyberOps lab account' -PasswordNeverExpires | Out-Null
    Log "User created: $($policy.localUser)"
}
foreach ($g in $policy.localGroups) {
    try { Add-LocalGroupMember -Group $g -Member $policy.localUser; Log "$($policy.localUser) added to $g" }
    catch [Microsoft.PowerShell.Commands.MemberExistsException] { }
}

# (c) Local account policies
net accounts /minpwlen:$($policy.minPasswordLength) /maxpwage:$($policy.maxPasswordAgeDays) /lockoutthreshold:$($policy.lockoutThreshold) | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'net accounts (password policy) failed' }
net accounts /lockoutduration:$($policy.lockoutMinutes) /lockoutwindow:$($policy.lockoutMinutes) | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'net accounts (lockout policy) failed' }
Log "Account policy enforced: minlen=$($policy.minPasswordLength) maxage=$($policy.maxPasswordAgeDays) lockout=$($policy.lockoutThreshold)"
Log "Policy version $($policy.version) applied OK"
