<#
.SYNOPSIS
  Install the unpacked package for the current user. No administrator rights needed.

  Users normally run install.ps1 from the repository root instead, which downloads
  the package and then calls this file. Run this one directly from an unpacked
  .zip, or from the repository after build.ps1 -Package.
#>
$ErrorActionPreference = "Stop"

$name = "KDE AI Usage Visualizer"
$file = "kde-ai-usage-visualizer.exe"
$source = $PSScriptRoot
if (-not (Test-Path "$source\$file")) { $source = Join-Path $PSScriptRoot "..\..\dist\windows" }
if (-not (Test-Path "$source\$file")) {
    throw "No package found. Run windows\scripts\build.ps1 -Package first."
}
$source = (Resolve-Path $source).Path
$target = Join-Path $env:LOCALAPPDATA "Programs\$name"
$exe = Join-Path $target $file

# Copy first and swap at the end, so a full disk or a locked file leaves the
# current version working.
foreach ($path in "$target.new", "$target.old") {
    if (Test-Path $path) { Remove-Item $path -Recurse -Force }
}
New-Item -ItemType Directory "$target.new" | Out-Null
Copy-Item "$source\*" "$target.new" -Recurse

. "$source\stop-app.ps1"
Stop-AiUsageApp $exe

if (Test-Path $target) { Rename-Item $target "$target.old" }
try {
    Rename-Item "$target.new" $target
} catch {
    if (Test-Path "$target.old") { Rename-Item "$target.old" $target; Start-Process $exe }
    throw
}
Remove-Item "$target.old" -Recurse -Force -ErrorAction SilentlyContinue

$shell = New-Object -ComObject WScript.Shell
$link = $shell.CreateShortcut((Join-Path ([Environment]::GetFolderPath("Programs")) "$name.lnk"))
$link.TargetPath = $exe
$link.WorkingDirectory = $target
$link.Save()

Start-Process $exe
Write-Output "Installed in $target"
Write-Output "The icon may be hidden behind the taskbar's ^ arrow: drag it out to keep it visible."
