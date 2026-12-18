#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'
$tag = 'CyberOps lab account'
$pw  = ConvertTo-SecureString $env:LAB_PASSWORD -AsPlainText -Force

if (-not (Get-LocalGroup -Name 'PowerUsersLab' -ErrorAction SilentlyContinue)) {
    New-LocalGroup -Name 'PowerUsersLab' -Description $tag | Out-Null
}
foreach ($name in 'AdminUser','PowerUser1','StandardUser') {
    if (-not (Get-LocalUser -Name $name -ErrorAction SilentlyContinue)) {
        New-LocalUser -Name $name -Password $pw -Description $tag -PasswordNeverExpires | Out-Null
        Add-LocalGroupMember -SID 'S-1-5-32-545' -Member $name      # built-in Users group
    }
}
try { Add-LocalGroupMember -Group 'PowerUsersLab' -Member 'PowerUser1' }
catch [Microsoft.PowerShell.Commands.MemberExistsException] { }
