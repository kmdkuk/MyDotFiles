$OutputEncoding = [System.Text.Encoding]::GetEncoding('utf-8')
$OutputEncoding = [Text.Encoding]::Default
$Env:HOME = $HOME

$ENV:Path = "${HOME}\bin;" + $ENV:Path

Set-Alias git hub

function Enter-GhqRepo {
  Set-Location $(ghq list  --full-path | peco)
}
Set-Alias ghq-cd Enter-GhqRepo

function Invoke-GhqGet() {
  $name = "kmdkuk"
  if ($1 -eq "") {
    name=$1
  }
  $url = "$(gh repo list $name -L 1000 --json url --jq '.[].url' | Sort-Object | peco)"
  if ("$url" -ne "") {
    ghq get $url
  }
}
Set-Alias ghq-get Invoke-GhqGet

function Update-AllGhqRepos() {
  ghq list | ghq get --update --parallel
}
Set-Alias ghq-update-all Update-AllGhqRepos

function Show-PecoHistory {
  $line = $null
  $cursor = $null
  [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)

  $items = [Microsoft.PowerShell.PSConsoleReadLine]::GetHistoryItems()
  [array]::Reverse($items)
  $selected = $items.CommandLine | Select-Object -Unique | peco --query "$line"

  if ($selected) {
    [Microsoft.PowerShell.PSConsoleReadLine]::Replace(0, $line.Length, ($selected -join "`n"))
  }
  [Microsoft.PowerShell.PSConsoleReadLine]::InvokePrompt()
}

Set-PSReadLineKeyHandler -Key Ctrl+r -ScriptBlock { Show-PecoHistory }

# Distribute ai/ when it changed (PowerShell port of ensure_ai_distributed in shell/functions/dotfiles.sh)
function Update-DotfilesAi {
  param(
    [Parameter(Mandatory)] [string]$DotfilesHome,
    [Parameter(Mandatory)] [string]$GitExe
  )
  $esc = [char]27
  $setupAi = Join-Path $DotfilesHome "windows\scripts\invoke-setup-ai.ps1"
  if (-not (Test-Path $setupAi)) { return }

  $rev = & $GitExe -C $DotfilesHome rev-parse "HEAD:ai" 2>$null
  if ($LASTEXITCODE -ne 0 -or -not $rev) { return }
  $rev = "$rev".Trim()

  # Cache file shared with bash
  $cacheDir = if ($env:XDG_CACHE_HOME) { $env:XDG_CACHE_HOME } else { Join-Path $HOME ".cache" }
  $revFile = Join-Path $cacheDir "dotfiles_ai_rev"
  if ((Test-Path $revFile) -and ((Get-Content $revFile -Raw).Trim() -eq $rev)) { return }

  # Leave the file alone on failure, so the next shell tries again
  try {
    . $setupAi
    Invoke-SetupAi $DotfilesHome
    if (-not (Test-Path $cacheDir)) { New-Item -ItemType Directory -Path $cacheDir -Force > $null }
    Set-Content -Path $revFile -Value $rev -NoNewline
  } catch {
    Write-Host "$esc[31mMyDotFiles: $_$esc[m"
  }
}

# Check dotfiles (PowerShell port of check_dirty_and_update in shell/functions/dotfiles.sh)
function Test-DotfilesUpdate {
  $dotfilesHome = if ($env:DOTFILES_HOME) { $env:DOTFILES_HOME } else { Join-Path $HOME "MyDotFiles" }
  # Call git.exe directly: `git` is aliased to hub above
  $gitCmd = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $gitCmd -or -not (Test-Path (Join-Path $dotfilesHome ".git"))) { return }
  $gitExe = $gitCmd.Source

  $esc = [char]27
  # Before the dirty check: a dirty tree is no reason to keep a stale ~/.claude
  Update-DotfilesAi $dotfilesHome $gitExe

  $status = & $gitExe -C $dotfilesHome status --porcelain 2>$null
  if ($status) {
    Write-Host "$esc[36m=== DOTFILES IS DIRTY ===$esc[m"
    Write-Host "$esc[33mThe dotfiles have been changed.$esc[m"
    Write-Host "$esc[36m=========================$esc[m"
    return
  }

  # Fetch at most once per interval (cache file shared with bash)
  $cacheDir = if ($env:XDG_CACHE_HOME) { $env:XDG_CACHE_HOME } else { Join-Path $HOME ".cache" }
  $lastFetchFile = Join-Path $cacheDir "dotfiles_last_fetch"
  $currentTime = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  $fetchInterval = if ($env:DOTFILES_FETCH_INTERVAL) { [int64]$env:DOTFILES_FETCH_INTERVAL } else { 300 } # Default 5 minutes
  $lastFetch = 0L
  if (Test-Path $lastFetchFile) {
    [void][int64]::TryParse((Get-Content $lastFetchFile -Raw).Trim(), [ref]$lastFetch)
  }
  if (($currentTime - $lastFetch) -ge $fetchInterval) {
    & $gitExe -C $dotfilesHome fetch origin *> $null
    if (-not (Test-Path $cacheDir)) { New-Item -ItemType Directory -Path $cacheDir -Force > $null }
    Set-Content -Path $lastFetchFile -Value $currentTime -NoNewline
  }

  # Compare with origin/master even when the fetch was skipped:
  # origin/master may already be ahead from an earlier fetch
  $counts = & $gitExe -C $dotfilesHome rev-list --left-right --count "HEAD...origin/master" 2>$null
  if (-not $counts) { return }
  $ahead, $behind = [int[]]($counts -split '\s+')
  $branch = & $gitExe -C $dotfilesHome rev-parse --abbrev-ref HEAD 2>$null

  if ($ahead -gt 0) {
    Write-Host "$esc[33mMyDotFiles: $ahead commit(s) not in origin/master (branch: $branch).$esc[m"
  }
  if ($behind -gt 0) {
    if ($branch -eq "master" -and $ahead -eq 0) {
      Write-Host "found MyDotFiles updated ($behind commit(s))"
      Write-Host "git -C $dotfilesHome pull --ff-only origin master"
      & $gitExe -C $dotfilesHome pull --ff-only origin master *> $null
      if ($LASTEXITCODE -ne 0) {
        Write-Host "$esc[31mMyDotFiles: pull failed. Run it manually.$esc[m"
      } else {
        # Added or removed skills need new links
        Update-DotfilesAi $dotfilesHome $gitExe
      }
    } else {
      Write-Host "$esc[33mMyDotFiles: origin/master has $behind new commit(s); not pulling on branch $branch.$esc[m"
    }
  }
}
Test-DotfilesUpdate

Invoke-Expression (&starship init powershell)

# Import the Chocolatey Profile that contains the necessary code to enable
# tab-completions to function for `choco`.
# Be aware that if you are missing these lines from your profile, tab completion
# for `choco` will not function.
# See https://ch0.co/tab-completion for details.
$ChocolateyProfile = "$env:ChocolateyInstall\helpers\chocolateyProfile.psm1"
if (Test-Path($ChocolateyProfile)) {
  Import-Module "$ChocolateyProfile"
}
