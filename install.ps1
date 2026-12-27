<#
.SYNOPSIS
  KDE AI Usage Visualizer - quick installer and updater for Windows 10/11.

    curl.exe -fsSL https://github.com/Mfarro1522/kde-ai-usage-visualizer/releases/latest/download/install.ps1 | Out-String | iex

.DESCRIPTION
  Downloads the latest release, verifies its checksum and installs it for the
  current user. No administrator rights needed.

  The package contains a copy of this file as update.ps1. The Update
  button of the app runs it with -Update (src/platform/windows).

  Keep this file ASCII: Windows PowerShell 5.1 misreads anything else. Do not use
  `exit` either: under `iex` it would close the user's terminal.

.PARAMETER Version
  Install this release instead of the latest one.

.PARAMETER Update
  Do nothing when the installed version is already the latest.
#>
param([string]$Version, [switch]$Update)

& {
    param([string]$Version, [bool]$Update)
    $ErrorActionPreference = "Stop"

    $releases = "https://github.com/Mfarro1522/kde-ai-usage-visualizer/releases"
    $security = @("--proto", "=https", "--tlsv1.2")
    if ($env:AIUSAGE_RELEASES_URL) { # tests
        $releases = $env:AIUSAGE_RELEASES_URL
        $security = @()
    }
    $asset = "kde-ai-usage-visualizer-windows-x64.zip"
    # Full paths: `curl` is an alias in PowerShell 5.1, and Git ships its own tar.
    $curl = "$env:SystemRoot\System32\curl.exe"
    $tar = "$env:SystemRoot\System32\tar.exe"
    $installed = "$env:LOCALAPPDATA\Programs\KDE AI Usage Visualizer\kde-ai-usage-visualizer.exe"

    if (-not [Environment]::Is64BitOperatingSystem) { throw "A 64-bit Windows is required." }

    function Get-File {
        param([string]$Url, [string]$OutFile)
        & $curl @security -fsSL --retry 3 --connect-timeout 15 -o $OutFile $Url
        if ($LASTEXITCODE -ne 0) { throw "Download failed: $Url" }
    }

    if (-not $Version) {
        # /releases/latest redirects to /releases/tag/vX.Y.Z. Unlike the REST API it
        # has no hourly limit per IP address.
        $url = & $curl @security -fsSLI --retry 3 --connect-timeout 15 -o NUL -w "%{url_effective}" "$releases/latest"
        if ($LASTEXITCODE -ne 0) { throw "Cannot reach $releases" }
        if ($url -notmatch '/tag/v(\d+\.\d+\.\d+)$') { throw "No published release found at $releases" }
        $Version = $Matches[1]
    }
    $Version = $Version.TrimStart("v")

    if ($Update -and (Test-Path $installed)) {
        $info = (Get-Item $installed).VersionInfo
        $current = [version]("{0}.{1}.{2}" -f $info.FileMajorPart, $info.FileMinorPart, $info.FileBuildPart)
        if ([version]$Version -le $current) {
            Write-Output "$current is the latest version."
            return
        }
    }

    $temp = Join-Path ([IO.Path]::GetTempPath()) ("aiusage-" + [guid]::NewGuid())
    New-Item -ItemType Directory $temp | Out-Null
    try {
        Write-Output "Downloading v$Version..."
        Get-File "$releases/download/v$Version/SHA256SUMS" "$temp\SHA256SUMS"
        Get-File "$releases/download/v$Version/$asset" "$temp\$asset"

        $line = Get-Content "$temp\SHA256SUMS" | Where-Object { $_ -match "^[0-9a-f]{64}  $([regex]::Escape($asset))$" }
        if (-not $line) { throw "$asset is not listed in SHA256SUMS." }
        if ((Get-FileHash "$temp\$asset" -Algorithm SHA256).Hash -ne $line.Substring(0, 64)) {
            throw "Checksum mismatch in $asset. Nothing was installed."
        }

        New-Item -ItemType Directory "$temp\package" | Out-Null
        & $tar -xf "$temp\$asset" -C "$temp\package"
        if ($LASTEXITCODE -ne 0) { throw "Could not unpack $asset" }
        # A separate process, because the execution policy usually blocks .ps1 files.
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$temp\package\install.ps1"
        if ($LASTEXITCODE -ne 0) { throw "Installation failed." }
    } finally {
        Remove-Item $temp -Recurse -Force -ErrorAction SilentlyContinue
    }
} -Version $Version -Update $Update.IsPresent
