#Requires -RunAsAdministrator
<#  Route 2: sweeps the target IP matrix, audits each laptop and runs defrag remotely.
    Example:  .\Invoke-RemotePolicyProbe.ps1 -Repo owner/name -DefragMode Analyze     (quick test)
              .\Invoke-RemotePolicyProbe.ps1 -Repo owner/name                         (real run: defrag C: /U /V) #>
param(
    [Parameter(Mandatory)][string]$Repo,
    [string]$Branch = 'main',
    [string]$Gateway = '192.168.88.1',
    [ValidateSet('Full','Analyze','Skip')][string]$DefragMode = 'Full',
    [int]$DefragTimeoutMinutes = 40,
    [pscredential]$Credential = (Get-Credential -UserName 'LabAdmin' -Message 'LabAdmin password (same on all laptops)'),
    [string]$OutDir = "$PWD\audit-output"
)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Test-Port([string]$Ip, [int]$Port) {
    $c = New-Object Net.Sockets.TcpClient
    try { if ($c.ConnectAsync($Ip, $Port).Wait(1000) -and $c.Connected) { 'OPEN' } else { 'CLOSED/FILTERED' } }
    catch { 'CLOSED/FILTERED' } finally { $c.Dispose() }
}

# 1. Target matrix from GitHub
$cfg = Invoke-RestMethod "https://raw.githubusercontent.com/$Repo/$Branch/q4-route2/targets.json"
Write-Host "`nTargets from GitHub: $($cfg.targets -join ', ')   Ports: $($cfg.ports -join ', ')" -ForegroundColor Cyan

# 2. Port sweep (the gateway is an extra row: 8291 is Winbox, so it is only open on the router)
$matrix = foreach ($ip in @($Gateway) + $cfg.targets) {
    $row = [ordered]@{ IP = $ip }
    foreach ($p in $cfg.ports) { $row["Port$p"] = Test-Port $ip $p }
    $row['WinRM'] = Test-Port $ip 5985
    [pscustomobject]$row
}
$matrix | Format-Table -AutoSize | Out-String -Width 160 | Write-Host

# 3. Remote audit: OS build, RDP, firewall, disk
$auditBlock = {
    $os  = Get-CimInstance Win32_OperatingSystem
    $cv  = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $ts  = 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server'
    $rdp = (Get-ItemProperty $ts).fDenyTSConnections -eq 0
    $nla = (Get-ItemProperty "$ts\WinStations\RDP-Tcp").UserAuthentication -eq 1
    $fw  = Get-NetFirewallProfile
    $c   = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'"
    [pscustomobject]@{
        ComputerName      = $env:COMPUTERNAME
        OS                = $os.Caption
        OSBuild           = "$($cv.CurrentBuild).$($cv.UBR)"
        RdpEnabled        = $rdp
        RdpRequiresNLA    = $nla
        RdpFirewallRules  = @(Get-NetFirewallRule -Group '@FirewallAPI.dll,-28752' -ErrorAction SilentlyContinue | Where-Object { "$($_.Enabled)" -eq 'True' }).Count
        FirewallProfiles  = ($fw | ForEach-Object { "$($_.Name)=$($_.Enabled)" }) -join '; '
        InboundAllowRules = @(Get-NetFirewallRule -Direction Inbound -Action Allow -Enabled True).Count
        DiskC             = "{0:N1} GB free of {1:N1} GB" -f ($c.FreeSpace/1GB), ($c.Size/1GB)
        Compliant         = ((-not $rdp) -or $nla) -and -not ($fw | Where-Object { "$($_.Enabled)" -ne 'True' })
    }
}
$defragBlock = {
    param($mode)
    $dir = 'C:\ProgramData\CyberOps'; New-Item -ItemType Directory $dir -Force | Out-Null
    $opts = if ($mode -eq 'Analyze') { 'C:','/A','/U','/V' } else { 'C:','/U','/V' }
    $text = ((& defrag.exe $opts 2>&1 | Out-String) -replace "`0", '').Trim()
    $code = $LASTEXITCODE
    $file = "$dir\defrag-$(Get-Date -Format 'yyyyMMdd-HHmmss').log"
    "Command: defrag $($opts -join ' ')`r`nComputer: $env:COMPUTERNAME`r`nExit code: $code`r`n`r`n$text" | Set-Content $file
    [pscustomobject]@{ Command = "defrag $($opts -join ' ')"; ExitCode = $code; LogOnClient = $file; Output = $text }
}

$live = @($matrix | Where-Object { $_.IP -ne $Gateway -and $_.WinRM -eq 'OPEN' } | ForEach-Object IP)
$audits = @{}; $errorsByIp = @{}; $defrags = @{}
foreach ($ip in $live) {
    Write-Host "Auditing $ip ..."
    try { $audits[$ip] = Invoke-Command -ComputerName $ip -Credential $Credential -ScriptBlock $auditBlock }
    catch { $errorsByIp[$ip] = $_.Exception.Message; Write-Warning "$ip : $($_.Exception.Message)" }
}

# 4. Remote defrag on all audited laptops in parallel
if ($DefragMode -ne 'Skip' -and $audits.Count) {
    Write-Host "Defrag ($DefragMode) running on: $($audits.Keys -join ', ')  - waiting up to $DefragTimeoutMinutes min" -ForegroundColor Cyan
    $jobs = @{}
    foreach ($ip in $audits.Keys) { $jobs[$ip] = Invoke-Command -ComputerName $ip -Credential $Credential -ScriptBlock $defragBlock -ArgumentList $DefragMode -AsJob }
    Wait-Job -Job @($jobs.Values) -Timeout ($DefragTimeoutMinutes * 60) | Out-Null
    foreach ($ip in $jobs.Keys) {
        if ($jobs[$ip].State -eq 'Completed') { $defrags[$ip] = Receive-Job $jobs[$ip] }
        else {
            $why = if ($jobs[$ip].State -eq 'Running') { 'TIMEOUT' } else { "$($jobs[$ip].ChildJobs[0].JobStateInfo.Reason)" }
            $defrags[$ip] = [pscustomobject]@{ Command = 'defrag'; ExitCode = $null; LogOnClient = $null; Output = "NOT COMPLETED: $why" }
            Stop-Job $jobs[$ip]
        }
    }
}

# 5. Consolidated report
$report = [ordered]@{
    GeneratedAt = (Get-Date).ToString('s'); GeneratedBy = "$env:COMPUTERNAME\$env:USERNAME"; DefragMode = $DefragMode
    PortMatrix  = $matrix
    Clients     = @(foreach ($ip in $cfg.targets) {
        $a = $audits[$ip]; $d = $defrags[$ip]
        [ordered]@{
            IP = $ip
            Status = if ($a) { if ($a.Compliant) { 'COMPLIANT' } else { 'NON-COMPLIANT' } } elseif ($errorsByIp[$ip]) { 'LOGIN/REMOTING FAILED' } else { 'UNREACHABLE' }
            Error  = $errorsByIp[$ip]
            Audit  = if ($a) { $a | Select-Object ComputerName,OS,OSBuild,RdpEnabled,RdpRequiresNLA,RdpFirewallRules,FirewallProfiles,InboundAllowRules,DiskC } else { $null }
            Defrag = if ($d) { $d | Select-Object Command,ExitCode,LogOnClient,Output } else { $null }
        }
    })
}
New-Item -ItemType Directory $OutDir -Force | Out-Null
$name = Join-Path $OutDir "compliance-audit-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
$report | ConvertTo-Json -Depth 6 | Set-Content "$name.json" -Encoding UTF8

$summary = $report.Clients | ForEach-Object {
    [pscustomobject]@{ IP = $_.IP; Computer = $_.Audit.ComputerName; Build = $_.Audit.OSBuild; RDP = $_.Audit.RdpEnabled
                       FwRDPRules = $_.Audit.RdpFirewallRules; DefragExit = $_.Defrag.ExitCode; Status = $_.Status } }
$lines = @("CYBEROPS COMPLIANCE AUDIT  $($report.GeneratedAt)  by $($report.GeneratedBy)", ($matrix | Format-Table -AutoSize | Out-String -Width 200), ($summary | Format-Table -AutoSize | Out-String -Width 200))
foreach ($c in $report.Clients) { if ($c.Defrag) { $lines += "===== DEFRAG $($c.IP) =====", $c.Defrag.Output, '' } }
$lines | Set-Content "$name.txt" -Encoding UTF8

$summary | Format-Table -AutoSize | Out-String -Width 160 | Write-Host
Write-Host "Saved: $name.json`n       $name.txt" -ForegroundColor Green
