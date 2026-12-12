# Run scripts/setup-ai.sh with Git Bash. Plain `bash` on Windows is the WSL launcher,
# so locate the bash that ships with git.
function Invoke-SetupAi {
    param(
        [Parameter(Mandatory)] [string]$DotfilesHome,
        [switch]$Check
    )
    $git = Get-Command git -CommandType Application -ErrorAction Stop | Select-Object -First 1
    $execPath = & $git.Source --exec-path
    $bash = Join-Path $execPath "..\..\..\bin\bash.exe"
    if (!(Test-Path $bash)) { throw "setup-ai: Git Bash not found at $bash" }

    $scriptArgs = @("$DotfilesHome\scripts\setup-ai.sh" -replace '\\', '/')
    if ($Check) { $scriptArgs += "--check" }
    & $bash @scriptArgs
    if ($LASTEXITCODE -ne 0) { throw "setup-ai failed (exit $LASTEXITCODE)" }
}
