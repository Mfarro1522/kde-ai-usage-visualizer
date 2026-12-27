# Shared by install.ps1 and uninstall.ps1.

function Stop-AiUsageApp {
    param([string]$Exe)
    $running = @(Get-Process ([IO.Path]::GetFileNameWithoutExtension($Exe)) -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -eq $Exe })
    if (-not $running) { return }
    # Ask first: a killed process leaves a dead icon in the tray.
    Start-Process $Exe -ArgumentList "--quit" -Wait
    foreach ($process in $running) {
        if (-not $process.WaitForExit(5000)) {
            Stop-Process $process -Force
            $process.WaitForExit()
        }
    }
}
