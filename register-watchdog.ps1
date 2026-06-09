$action = New-ScheduledTaskAction -Execute 'C:\Users\33693\.openclaw\watchdog.cmd'
$trigger = New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 5) -RepetitionDuration (New-TimeSpan -Days 365)
Register-ScheduledTask -TaskName 'OpenClaw Watchdog' -Action $action -Trigger $trigger -Force
Write-Host "Done."
