$ErrorActionPreference = "Stop"

$ScriptRoot = $PSScriptRoot
$ConfigPath = Join-Path $ScriptRoot "packages.json"

# The winget.exe app-execution alias can be unusable ("cannot access the file")
# in elevated shells or on fresh installs. Verify it actually runs, and fall back
# to the real exe inside the App Installer package.
function Resolve-Winget {
    $cmd = Get-Command winget -ErrorAction SilentlyContinue
    if ($cmd) {
        try {
            & $cmd.Source --version *> $null
            if ($LASTEXITCODE -eq 0) { return $cmd.Source }
        }
        catch { }
    }

    $pkg = Get-ChildItem "$env:ProgramFiles\WindowsApps" -Filter "Microsoft.DesktopAppInstaller_*_8wekyb3d8bbwe" -Directory -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending | Select-Object -First 1
    if ($pkg) {
        $exe = Join-Path $pkg.FullName "winget.exe"
        if (Test-Path $exe) { return $exe }
    }
    return $null
}

$Winget = Resolve-Winget
if (!$Winget) {
    Write-Output "Registering App Installer (winget)..."
    try {
        Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe -ErrorAction Stop
        $Winget = Resolve-Winget
    }
    catch {
        Write-Warning "Failed to register App Installer: $_"
    }
}
if (!$Winget) {
    Write-Warning "winget is not usable. Update 'App Installer' from Microsoft Store, then re-run. Skipping Winget import."
    exit 0
}

if (!(Test-Path $ConfigPath)) {
    Write-Error "Configuration file not found at $ConfigPath"
    exit 1
}

Write-Output "Importing Winget packages from $ConfigPath..."
& $Winget import -i $ConfigPath --accept-package-agreements --accept-source-agreements

Write-Output "Done."
