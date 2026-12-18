# Peer verification. Run on YOUR laptop, screenshot the output, send it to the lead of that question.
#   .\Verify-Lab.ps1 -Question 1
param([Parameter(Mandatory)][ValidateSet(1,2,3,4)][int]$Question)

function Check($name, [scriptblock]$test) {
    try { $r = & $test; $ok = [bool]$r } catch { $r = $_.Exception.Message; $ok = $false }
    Write-Host ("[{0}] {1}  ->  {2}" -f $(if ($ok) {'PASS'} else {'FAIL'}), $name, ($r -join ', ')) -ForegroundColor $(if ($ok) {'Green'} else {'Red'})
}
function Web($u) { $r = Invoke-WebRequest $u -UseBasicParsing -TimeoutSec 8; if ($r.Content -match 'CyberCorp') { "HTTP $($r.StatusCode), team page loaded" } else { throw 'Page opened but it is not the team page' } }

$ip = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object IPAddress -like '192.168.88.*' | Select-Object -First 1)
Write-Host "`n=== Q$Question verification | $env:COMPUTERNAME | $($ip.IPAddress) | $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') ===" -ForegroundColor Cyan

switch ($Question) {
  1 {
    Check 'IP given by DHCP (.10-.50)' { if ($ip.PrefixOrigin -eq 'Dhcp' -and [int]($ip.IPAddress.Split('.')[3]) -in 10..50) { $ip.IPAddress } }
    Check 'DHCP server and lease'      { $c = Get-CimInstance Win32_NetworkAdapterConfiguration | Where-Object DHCPServer -eq '192.168.88.1' | Select-Object -First 1; if ($c) { "server $($c.DHCPServer), lease $([int]($c.DHCPLeaseExpires - $c.DHCPLeaseObtained).TotalSeconds)s" } }
    Check 'Ping gateway 192.168.88.1'  { Test-Connection 192.168.88.1 -Count 2 -Quiet }
    Check 'Ping 8.8.8.8 (NAT)'         { Test-Connection 8.8.8.8 -Count 2 -Quiet }
    Check 'DNS through router'         { (Resolve-DnsName google.com -Type A -Server 192.168.88.1 -DnsOnly -ErrorAction Stop).IPAddress | Select-Object -First 1 }
    Check 'Port forward :8080 to Member 2' { Web 'http://192.168.88.1:8080/' }
  }
  2 {
    Check 'Portal by IP'              { Web 'http://192.168.88.11/' }
    Check 'Portal by name'            { Web 'http://cybercorp.local/' }
    $unc = '\\192.168.88.11\LabData'
    foreach ($t in @(@{U='AdminUser';W=$true;F=$true}, @{U='PowerUser1';W=$true;F=$false}, @{U='StandardUser';W=$false;F=$false})) {
        $u = $t.U
        $cred = Get-Credential -UserName "192.168.88.11\$u" -Message "Password of $u (lab password from Member 2)"
        try { New-PSDrive -Name LabT -PSProvider FileSystem -Root $unc -Credential $cred -ErrorAction Stop | Out-Null }
        catch { Write-Host "[FAIL] $u could not log in -> $($_.Exception.Message)" -ForegroundColor Red; continue }
        $tmp = "LabT:\test-$u-$env:COMPUTERNAME.txt"
        Check "$u READ should be allowed" { Get-Content LabT:\welcome.txt -ErrorAction Stop | Out-Null; 'allowed' }
        $w = try { 'x' | Set-Content $tmp -ErrorAction Stop; Remove-Item $tmp -ErrorAction Stop; $true } catch { $false }
        Check "$u WRITE should be $(if ($t.W) {'allowed'} else {'denied'})" { if ($w -eq $t.W) { if ($w) {'allowed'} else {'denied'} } else { throw "unexpected: write allowed=$w" } }
        icacls "$unc\welcome.txt" /grant '*S-1-5-32-545:(R)' 2>&1 | Out-Null; $f = $LASTEXITCODE -eq 0
        if ($f) { icacls "$unc\welcome.txt" /remove:g '*S-1-5-32-545' 2>&1 | Out-Null }
        Check "$u CHANGE PERMISSIONS should be $(if ($t.F) {'allowed'} else {'denied'})" { if ($f -eq $t.F) { if ($f) {'allowed'} else {'denied'} } else { throw "unexpected: allowed=$f" } }
        Remove-PSDrive LabT -Force
        net use $unc /delete /y 2>&1 | Out-Null
    }
    Write-Host 'Backup files: ask Member 2 to show  Get-ChildItem C:\Backups  on his laptop.' -ForegroundColor Yellow
  }
  3 {
    Check 'Agent task exists'          { (Get-ScheduledTask CyberOps-PolicyAgent -ErrorAction Stop).State }
    Check 'Wallpaper from policy'      { $w = (Get-ItemProperty 'HKCU:\Control Panel\Desktop').WallPaper; if ($w -like 'C:\ProgramData\CyberOps\*') { $w } else { throw "current: $w" } }
    Check 'LabAdmin account'           { $u = Get-LocalUser LabAdmin -ErrorAction Stop; "enabled=$($u.Enabled)" }
    Check 'LabAdmin in Administrators' { (Get-LocalGroupMember -SID S-1-5-32-544 -ErrorAction Stop | Where-Object Name -like '*\LabAdmin').Name }
    Get-LocalUser | Format-Table Name, Enabled, Description | Out-Host
    net accounts
    Write-Host '--- last policy log lines ---'; Get-Content C:\ProgramData\CyberOps\policy.log -Tail 8
  }
  4 {
    Check 'WinRM running'              { if ((Get-Service WinRM).Status -eq 'Running') { 'Running' } }
    $log = Get-ChildItem C:\ProgramData\CyberOps\defrag-*.log -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
    Check 'Defrag log on this laptop'  { $log.FullName }
    if ($log) { Get-Content $log.FullName | Where-Object { $_ -notmatch '% complete' } | Select-Object -First 45 }
    Write-Host "Now find $($ip.IPAddress) in Member 4's compliance-audit .txt and confirm the row." -ForegroundColor Yellow
  }
}
