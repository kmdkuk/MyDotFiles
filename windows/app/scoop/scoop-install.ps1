# Install Scoop as a standard user. The Scoop installer refuses to run elevated.
# On CI (elevated, non-interactive runner) de-elevation via runas does not work,
# so install with -RunAsAdmin there instead.
$ErrorActionPreference = "Stop"

if (Get-Command scoop -ErrorAction SilentlyContinue) {
    Write-Output "Scoop already installed. Skipping."
    exit 0
}

$IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if ($IsAdmin -and !$env:CI) {
    Write-Error "Run this script from a non-elevated shell (or via windows\scripts\invoke-unelevated.ps1)."
    exit 1
}

Write-Output "Installing Scoop..."
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
$Installer = [scriptblock]::Create((Invoke-RestMethod -Uri https://get.scoop.sh))
if ($IsAdmin) {
    & $Installer -RunAsAdmin
}
else {
    & $Installer
}
Write-Output "Scoop installed."
