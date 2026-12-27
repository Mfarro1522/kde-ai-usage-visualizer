<#
.SYNOPSIS
  Remove the app of the current user.

.PARAMETER Purge
  Also delete the settings, the cache and the saved credentials.
#>
param([switch]$Purge)
$ErrorActionPreference = "Stop"

$name = "KDE AI Usage Visualizer"
$target = Join-Path $env:LOCALAPPDATA "Programs\$name"
$exe = Join-Path $target "kde-ai-usage-visualizer.exe"

. "$PSScriptRoot\stop-app.ps1"
Stop-AiUsageApp $exe
# Same value name as windows/src/autostart.cpp.
Remove-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run" -Name $name -ErrorAction SilentlyContinue
$link = Join-Path ([Environment]::GetFolderPath("Programs")) "$name.lnk"
foreach ($path in @($link, $target)) {
    if (Test-Path $path) { Remove-Item $path -Recurse -Force }
}
if ($Purge) {
    $data = Join-Path $env:LOCALAPPDATA "aiusage"
    if (Test-Path $data) { Remove-Item $data -Recurse -Force }
    Write-Output "Uninstalled, including settings and credentials."
} else {
    Write-Output "Uninstalled. Settings and credentials are still in $env:LOCALAPPDATA\aiusage (use -Purge to delete them)."
}
