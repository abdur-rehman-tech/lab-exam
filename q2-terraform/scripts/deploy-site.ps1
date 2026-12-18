#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'
$src    = Join-Path $PSScriptRoot '..\site\index.html'
$appcmd = "$env:windir\System32\inetsrv\appcmd.exe"
$site   = 'Default Web Site'

Copy-Item $src 'C:\inetpub\wwwroot\index.html' -Force

$bindings = (& $appcmd list site $site /text:bindings) -join ''
if ($bindings -notmatch 'cybercorp\.local') {
    & $appcmd set site "/site.name:$site" "/+bindings.[protocol='http',bindingInformation='*:80:cybercorp.local']"
    if ($LASTEXITCODE -ne 0) { throw 'Could not add the cybercorp.local binding' }
}
if ((& $appcmd list site $site /text:state) -ne 'Started') { & $appcmd start site $site }

$r = Invoke-WebRequest 'http://127.0.0.1/' -UseBasicParsing
Write-Host "Local site test: HTTP $($r.StatusCode), $($r.RawContentLength) bytes"
