#Requires -RunAsAdministrator
# Run ONCE on each client laptop. Creates a scheduled task that pulls the policy from GitHub every 2 minutes.
param([Parameter(Mandatory)][string]$Repo, [string]$Branch = 'main')   # Repo = owner/name

$ErrorActionPreference = 'Stop'
$dir  = 'C:\ProgramData\CyberOps'
$base = "https://raw.githubusercontent.com/$Repo/$Branch/q3-route1"
New-Item -ItemType Directory $dir -Force | Out-Null
# Only admins may change files here, because the task runs them with admin rights
icacls $dir /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-32-545:(OI)(CI)RX' | Out-Null

# Save original settings once, so Cleanup-Lab.ps1 can restore them
if (-not (Test-Path "$dir\original-policy.inf")) {
    secedit /export /cfg "$dir\original-policy.inf" /areas SECURITYPOLICY | Out-Null
    (Get-ItemProperty 'HKCU:\Control Panel\Desktop').WallPaper | Set-Content "$dir\original-wallpaper.txt"
}

if (-not (Get-LocalUser LabAdmin -ErrorAction SilentlyContinue)) {
    do { $pw = Read-Host 'Choose LabAdmin password (min 8 chars, SAME on all 4 laptops)' -AsSecureString } while ($pw.Length -lt 8)
    $pw | Export-Clixml "$dir\labadmin.xml"        # encrypted by Windows for this user on this laptop
}

# The pull agent
@"
`$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
try {
    `$t = [DateTime]::UtcNow.Ticks
    Invoke-WebRequest "$base/Set-ClientPolicy.ps1?t=`$t" -Headers @{ 'Cache-Control' = 'no-cache' } -OutFile '$dir\Set-ClientPolicy.ps1' -UseBasicParsing
    & '$dir\Set-ClientPolicy.ps1' -BaseUrl '$base'
} catch {
    Add-Content '$dir\policy.log' ("{0}  ERROR  {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), `$_)
    Write-Host "ERROR: `$_" -ForegroundColor Red
    exit 1
}
"@ | Set-Content "$dir\Pull-ClientPolicy.ps1"

$me       = [Security.Principal.WindowsIdentity]::GetCurrent().Name
$action   = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File $dir\Pull-ClientPolicy.ps1"
$triggers = @((New-ScheduledTaskTrigger -AtLogOn -User $me),
              (New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 2)))
$who      = New-ScheduledTaskPrincipal -UserId $me -LogonType Interactive -RunLevel Highest
$set      = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
Register-ScheduledTask -TaskName 'CyberOps-PolicyAgent' -Action $action -Trigger $triggers -Principal $who -Settings $set -Force | Out-Null

Write-Host "Agent installed for $me. First policy pull:" -ForegroundColor Green
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$dir\Pull-ClientPolicy.ps1"
