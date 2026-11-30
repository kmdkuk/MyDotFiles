# Install Scoop as a standard user. The Scoop installer refuses to run elevated.
$ErrorActionPreference = "Stop"

if (Get-Command scoop -ErrorAction SilentlyContinue) {
    Write-Output "Scoop already installed. Skipping."
    exit 0
}

$IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if ($IsAdmin) {
    Write-Error "Run this script from a non-elevated shell (or via windows\scripts\invoke-unelevated.ps1)."
    exit 1
}

Write-Output "Installing Scoop..."
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
Invoke-RestMethod -Uri https://get.scoop.sh | Invoke-Expression
Write-Output "Scoop installed."
