# Run a script with a de-elevated (standard user) token from an elevated shell,
# wait for it to finish, and exit with its exit code.
# Needed for tools such as Scoop that refuse to run as administrator.
param(
    [Parameter(Mandatory = $true)]
    [string]$ScriptPath,
    [int]$TimeoutMinutes = 30
)

$ErrorActionPreference = "Stop"

$ScriptPath = (Resolve-Path $ScriptPath).Path
$Sentinel = Join-Path $env:TEMP ("unelevated-{0}.exitcode" -f [guid]::NewGuid().ToString("N"))

# Child writes its exit code to $Sentinel so we can wait for it (runas returns immediately).
$Inner = "try { & '$ScriptPath'; `$c = `$LASTEXITCODE; if (`$null -eq `$c) { `$c = 0 } } catch { Write-Host `$_; `$c = 1 }; Set-Content -Path '$Sentinel' -Value `$c"
$Cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -Command \`"$Inner\`""

# The \" above is for runas. PowerShell 7.3+ would escape it a second time, and
# the child would print the command instead of running it. 5.1 ignores this.
$PSNativeCommandArgumentPassing = 'Legacy'

Write-Output "Launching de-elevated: $ScriptPath"
& runas.exe /trustlevel:0x20000 $Cmd
if ($LASTEXITCODE -ne 0) {
    Write-Error "Failed to launch de-elevated process (runas exit code $LASTEXITCODE)"
    exit 1
}

$Deadline = (Get-Date).AddMinutes($TimeoutMinutes)
while (!(Test-Path $Sentinel)) {
    if ((Get-Date) -gt $Deadline) {
        Write-Error "Timed out waiting for de-elevated process: $ScriptPath"
        exit 1
    }
    Start-Sleep -Seconds 2
}

$ExitCode = [int](Get-Content $Sentinel -Raw).Trim()
Remove-Item $Sentinel -Force -ErrorAction SilentlyContinue
exit $ExitCode
