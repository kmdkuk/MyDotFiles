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

# Check dotfiles (PowerShell port of check_dirty_and_update in shell/functions/dotfiles.sh)
function Test-DotfilesUpdate {
  $dotfilesHome = if ($env:DOTFILES_HOME) { $env:DOTFILES_HOME } else { Join-Path $HOME "MyDotFiles" }
  # Call git.exe directly: `git` is aliased to hub above
  $gitCmd = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $gitCmd -or -not (Test-Path (Join-Path $dotfilesHome ".git"))) { return }
  $gitExe = $gitCmd.Source

  $status = & $gitExe -C $dotfilesHome status --porcelain 2>$null
  $diff = & $gitExe -C $dotfilesHome diff --stat --cached origin/master 2>$null
  if (-not $status -and -not $diff) {
    # Check last fetch time to avoid frequent fetching (shared with bash)
    $cacheDir = if ($env:XDG_CACHE_HOME) { $env:XDG_CACHE_HOME } else { Join-Path $HOME ".cache" }
    $lastFetchFile = Join-Path $cacheDir "dotfiles_last_fetch"
    $currentTime = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    $fetchInterval = if ($env:DOTFILES_FETCH_INTERVAL) { [int64]$env:DOTFILES_FETCH_INTERVAL } else { 3600 } # Default 1 hour

    if (Test-Path $lastFetchFile) {
      $lastFetch = 0L
      if ([int64]::TryParse((Get-Content $lastFetchFile -Raw).Trim(), [ref]$lastFetch) -and
          ($currentTime - $lastFetch) -lt $fetchInterval) {
        return
      }
    }

    & $gitExe -C $dotfilesHome fetch origin *> $null
    if (-not (Test-Path $cacheDir)) { New-Item -ItemType Directory -Path $cacheDir -Force > $null }
    Set-Content -Path $lastFetchFile -Value $currentTime -NoNewline

    $originDiff = & $gitExe -C $dotfilesHome diff --stat --cached origin/master 2>$null
    if ($originDiff) {
      Write-Host "found MyDotFiles updated"
      Write-Host "git -C $dotfilesHome pull origin master"
      & $gitExe -C $dotfilesHome pull origin master *> $null
    }
    return
  }

  $esc = [char]27
  Write-Host "$esc[36m=== DOTFILES IS DIRTY ===$esc[m"
  Write-Host "$esc[33mThe dotfiles have been changed.$esc[m"
  $ahead = & $gitExe -C $dotfilesHome rev-list --count "@{upstream}..HEAD" 2>$null
  if (-not $ahead) { $ahead = & $gitExe -C $dotfilesHome rev-list --count "origin/master..HEAD" 2>$null }
  if ($ahead -and [int]$ahead -gt 0) {
    Write-Host "$esc[33m$ahead commit(s) not pushed. Run: git -C $dotfilesHome push$esc[m"
  }
  Write-Host "$esc[36m=========================$esc[m"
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
