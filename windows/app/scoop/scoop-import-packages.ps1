$ErrorActionPreference = "Stop"

$ScriptRoot = $PSScriptRoot
$ConfigPath = Join-Path $ScriptRoot "packages.json"

# Scoop should run as a standard user; re-run this script de-elevated if needed.
# Skipped on CI, where runas cannot de-elevate from the non-interactive runner.
$IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if ($IsAdmin -and !$env:CI) {
    & (Join-Path $ScriptRoot "..\..\scripts\invoke-unelevated.ps1") -ScriptPath $PSCommandPath
    exit $LASTEXITCODE
}

# Pick up shims installed earlier in this session's parent
$env:PATH = "$HOME\scoop\shims;$env:PATH"

if (!(Get-Command scoop -ErrorAction SilentlyContinue)) {
    Write-Warning "Scoop command is not found. Skipping."
    exit 0
}

if (!(Test-Path $ConfigPath)) {
    Write-Error "Configuration file not found at $ConfigPath"
    exit 1
}

Write-Output "Importing Scoop packages from $ConfigPath..."

# Import packages from JSON
scoop import $ConfigPath

Write-Output "Done."
