<#
.SYNOPSIS
  Build, test and package the Windows tray app.

.EXAMPLE
  .\windows\scripts\build.ps1            # build + tests
  .\windows\scripts\build.ps1 -Package   # also create dist\windows and a .zip

  Needs MSYS2 (https://www.msys2.org) with these packages:
    pacman -S mingw-w64-ucrt-x86_64-{gcc,cmake,ninja,qt6-base,qt6-declarative,qt6-svg,qt6-tools}
#>
param(
    [string]$Msys = "C:\msys64",
    [switch]$Package,
    [switch]$SkipTests
)
$ErrorActionPreference = "Stop"

$root = (Resolve-Path "$PSScriptRoot\..\..").Path
$bin = Join-Path $Msys "ucrt64\bin"
$build = Join-Path $root "build"
if (-not (Test-Path "$bin\cmake.exe")) {
    throw "Toolchain not found in $bin. Run: Get-Help $PSCommandPath"
}
$env:PATH = "$bin;$env:PATH"

function Invoke-Tool {
    param([string]$Exe, [string[]]$Arguments)
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Exe failed with exit code $LASTEXITCODE" }
}

Invoke-Tool cmake @("-S", $root, "-B", $build, "-G", "Ninja", "-DCMAKE_BUILD_TYPE=Release")
Invoke-Tool cmake @("--build", $build)
if (-not $SkipTests) {
    Invoke-Tool ctest @("--test-dir", $build, "-j", "8", "--timeout", "90", "--output-on-failure")
}
if (-not $Package) { return }

$dist = Join-Path $root "dist\windows"
if (Test-Path $dist) { Remove-Item $dist -Recurse -Force }
New-Item -ItemType Directory $dist | Out-Null
$exe = Join-Path $dist "kde-ai-usage-visualizer.exe"
Copy-Item "$build\app\kde-ai-usage-visualizer.exe" $exe
Copy-Item "$build\app\resources" $dist -Recurse
Copy-Item "$root\LICENSE", "$root\NOTICE" $dist
Copy-Item "$PSScriptRoot\install.ps1", "$PSScriptRoot\uninstall.ps1", "$PSScriptRoot\stop-app.ps1" $dist
Copy-Item "$root\install.ps1" "$dist\update.ps1"

$deploy = @("windeployqt6.exe", "windeployqt-qt6.exe") |
    ForEach-Object { Join-Path $bin $_ } | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $deploy) { throw "windeployqt not found: install mingw-w64-ucrt-x86_64-qt6-tools" }
# org.kde.* and io.github.* are embedded in the executable, so windeployqt's
# warnings about those modules are expected.
Invoke-Tool $deploy @("--release", "--no-translations", "--no-system-d3d-compiler",
    "--no-opengl-sw", "--verbose", "0", "--qmldir", "$root\contents\ui", "--qmldir", "$root\windows", $exe)

# Control styles we never load (only AiusageBreeze, Fusion and its Basic parts are used).
foreach ($style in "FluentWinUI3", "Imagine", "Material", "Universal", "Windows") {
    Remove-Item "$dist\qml\QtQuick\Controls\$style" -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item "$dist\Qt6QuickControls2$style*.dll" -Force
}

# windeployqt knows Qt's own DLLs, not the MSYS2 libraries they depend on.
$pending = New-Object System.Collections.Queue
Get-ChildItem $dist -Recurse -Include *.dll, *.exe | ForEach-Object { $pending.Enqueue($_.FullName) }
while ($pending.Count) {
    $file = $pending.Dequeue()
    foreach ($line in (& "$bin\objdump.exe" -p $file | Select-String "DLL Name: (.+)$")) {
        $name = $line.Matches[0].Groups[1].Value.Trim()
        $source = Join-Path $bin $name
        $target = Join-Path $dist $name
        if ((Test-Path $source) -and -not (Test-Path $target)) {
            Copy-Item $source $target
            $pending.Enqueue($target)
        }
    }
}

# MSYS2 builds Qt with other default directories than the ones windeployqt fills.
[IO.File]::WriteAllText("$dist\qt.conf", "[Paths]`nPrefix = .`nPlugins = .`nQmlImports = qml`n")

# Run the smoke test from inside the package, without the toolchain on PATH, to
# prove that nothing is missing on a machine without MSYS2.
if (-not $SkipTests) {
    $extra = "test_windows_app.exe", "Qt6Test.dll"
    Copy-Item "$build\app\test_windows_app.exe", "$bin\Qt6Test.dll" $dist
    $savedPath = $env:PATH
    try {
        $env:QT_FORCE_STDERR_LOGGING = "1"
        $env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
        Invoke-Tool "$dist\test_windows_app.exe" @("-silent")
    } finally {
        $env:PATH = $savedPath
        Remove-Item Env:\QT_FORCE_STDERR_LOGGING
        $extra | ForEach-Object { Remove-Item "$dist\$_" -Force }
    }
}

# No version in the name: installers build the URL from the tag alone.
$zip = Join-Path $root "dist\kde-ai-usage-visualizer-windows-x64.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Push-Location $dist
try { Invoke-Tool cmake @("-E", "tar", "cf", $zip, "--format=zip", ".") } finally { Pop-Location }
Write-Output "Package: $zip"
