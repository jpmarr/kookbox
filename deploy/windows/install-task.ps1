#Requires -RunAsAdministrator
# Registers a "kookbox" scheduled task that runs kookbox.cmd as you when Windows starts,
# and lets phones on Private networks reach it. Keep this next to kookbox.exe and kookbox.cmd.
# -AtLogOn starts it when you sign in instead, in your desktop session.
param([switch]$AtLogOn)

$ErrorActionPreference = 'Stop'
$exe = Join-Path $PSScriptRoot 'kookbox.exe'
$launcher = Join-Path $PSScriptRoot 'kookbox.cmd'
foreach ($f in $exe, $launcher) {
    if (-not (Test-Path $f)) { throw "$f not found: keep this script next to kookbox.exe and kookbox.cmd" }
}
$user = [Security.Principal.WindowsIdentity]::GetCurrent().Name

if ($AtLogOn) {
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive
} else {
    $trigger = New-ScheduledTaskTrigger -AtStartup
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType S4U
}
$action = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\cmd.exe" -Argument "/c `"`"$launcher`"`"" -WorkingDirectory $PSScriptRoot
$settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -Priority 5 `
    -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) `
    -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName kookbox -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null

Remove-NetFirewallRule -DisplayName kookbox -ErrorAction SilentlyContinue
New-NetFirewallRule -DisplayName kookbox -Direction Inbound -Action Allow -Profile Private -Program $exe | Out-Null

Start-ScheduledTask -TaskName kookbox
Write-Host "kookbox is running as $user. Its log, with the first-run owner link, is kookbox.log in the data folder set in kookbox.cmd."
