$ErrorActionPreference = "Stop"

${DOTFILES_HOME} = "$HOME\MyDotFiles"
if (!(Test-Path -Path ${DOTFILES_HOME} )) {
    git clone https://github.com/kmdkuk/MyDotFiles.git ${DOTFILES_HOME}
}

Write-Output "prepare symlink"
# starship
Write-Output "starship"
New-Item -Force -Type SymbolicLink $HOME\.config\starship.toml -Value ${DOTFILES_HOME}\.config\starship.toml

# vim
Write-Output "vim"
New-Item -Force -Type SymbolicLink $HOME\.vimrc -Value ${DOTFILES_HOME}\home\.vimrc

# git
Write-Output "git"
if (!(Test-Path -Path $HOME\.config\git)) {
    mkdir -p $HOME\.config\git
}
New-Item -Force -Type SymbolicLink $HOME\.config\git\config -Value ${DOTFILES_HOME}\.config\git\config
New-Item -Force -Type SymbolicLink C:\ProgramData\Git\config -Value ${DOTFILES_HOME}\.config\git\config
New-Item -Force -Type SymbolicLink $HOME\.config\git\template -Value ${DOTFILES_HOME}\.config\git\template
New-Item -Force -Type SymbolicLink $HOME\.config\git\ignore -Value ${DOTFILES_HOME}\.config\git\ignore
New-Item -Force -Type SymbolicLink $HOME\.config\git\local.config -Value ${DOTFILES_HOME}\.config\git\win.config

# wezterm
Write-Output "wezterm"
if (!(Test-Path -Path $HOME\.config\wezterm)) {
    mkdir -p $HOME\.config\wezterm
}
New-Item -Force -Type SymbolicLink $HOME\.config\wezterm\wezterm.lua -Value ${DOTFILES_HOME}\.config\wezterm\wezterm.lua
New-Item -Force -Type SymbolicLink $HOME\.config\wezterm\keybinds.lua -Value ${DOTFILES_HOME}\.config\wezterm\keybinds.lua

# claude
# Shared with WSL via setup.sh. Skills come from the private repo (kmdkuk/MyDotFiles-private)
# and are linked only when it is cloned to $HOME\MyDotFiles-private.
# An existing real directory/file is moved aside (not deleted) before linking, since
# New-Item -Force cannot replace a non-empty directory with a symlink.
Write-Output "claude"
${PRIVATE_DOTFILES_HOME} = "$HOME\MyDotFiles-private"
if (!(Test-Path -Path $HOME\.claude)) {
    mkdir -p $HOME\.claude
}
$ClaudeLinks = @{
    "CLAUDE.md"  = "${DOTFILES_HOME}\.claude\CLAUDE.md"
    "WRITING.md" = "${DOTFILES_HOME}\.claude\WRITING.md"
    "commands"   = "${DOTFILES_HOME}\.claude\commands"
}
if (Test-Path -Path ${PRIVATE_DOTFILES_HOME}) {
    git -C ${PRIVATE_DOTFILES_HOME} pull origin main
    $ClaudeLinks["skills"] = "${PRIVATE_DOTFILES_HOME}\.claude\skills"
}
else {
    Write-Output "  skip skills: clone kmdkuk/MyDotFiles-private to ${PRIVATE_DOTFILES_HOME} to enable"
}
foreach ($Name in $ClaudeLinks.Keys) {
    $Target = "$HOME\.claude\$Name"
    $Item = Get-Item -Force $Target -ErrorAction SilentlyContinue
    if ($Item -and $Item.LinkType -ne "SymbolicLink") {
        $Backup = "$Target.bak-$(Get-Date -Format yyyyMMddHHmmss)"
        Write-Output "  moving existing $Target -> $Backup"
        Move-Item $Target $Backup
    }
    New-Item -Force -Type SymbolicLink $Target -Value $ClaudeLinks[$Name] | Out-Null
}

# Powershell profile
Write-Output "Powershell profile"
# Documents may be redirected (e.g. OneDrive), so don't assume $HOME\Documents.
$ProfileProject = ${DOTFILES_HOME} + "\windows\Microsoft.PowerShell_profile.ps1"
$RedirectedDocs = [Environment]::ExpandEnvironmentVariables((Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' -ErrorAction SilentlyContinue).Personal)
$DocumentsDirs = @("$HOME\Documents", $RedirectedDocs, [Environment]::GetFolderPath("MyDocuments")) |
    Where-Object { ![string]::IsNullOrWhiteSpace($_) -and $_ -notmatch '^%' } | Select-Object -Unique
foreach ($Docs in $DocumentsDirs) {
    foreach ($Target in @(
            "$Docs\WindowsPowerShell\Microsoft.VSCode_profile.ps1",
            "$Docs\WindowsPowerShell\Microsoft.PowerShell_profile.ps1",
            "$Docs\PowerShell\Microsoft.PowerShell_profile.ps1")) {
        New-Item -Force -ItemType Directory (Split-Path $Target) | Out-Null
        New-Item -Force -Type SymbolicLink $Target -Value $ProfileProject
    }
}

# Install tools
$NO_INSTALL = $env:NO_INSTALL
if ([string]::IsNullOrEmpty($NO_INSTALL)) {
    $NO_INSTALL = "0"
}

if ($NO_INSTALL -eq "0") {
    Write-Output "Installing tools..."
    
    # Chocolatey
    # https://chocolatey.org/install
    if (!(Get-Command choco -ErrorAction SilentlyContinue)) {
        Write-Output "Installing Chocolatey..."
        Set-ExecutionPolicy Bypass -Scope Process -Force; [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072; Invoke-Expression ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))
    }

    # Scoop
    # https://scoop.sh/
    if (!(Get-Command scoop -ErrorAction SilentlyContinue)) {
        # Scoop refuses to be installed as administrator, so de-elevate when needed.
        # On CI (non-interactive runner) runas cannot de-elevate, so scoop-install.ps1
        # installs with -RunAsAdmin there instead.
        $ScoopInstall = Join-Path ${DOTFILES_HOME} "windows\app\scoop\scoop-install.ps1"
        $IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        if ($IsAdmin -and !$env:CI) {
            & (Join-Path ${DOTFILES_HOME} "windows\scripts\invoke-unelevated.ps1") -ScriptPath $ScoopInstall
        }
        else {
            & $ScoopInstall
        }

        # Make scoop available in the current session
        $env:PATH = "$HOME\scoop\shims;$env:PATH"
    }

    # Import packages
    $ImportScript = Join-Path ${DOTFILES_HOME} "windows\scripts\import-packages.ps1"
    if (Test-Path $ImportScript) {
        Write-Output "Running import-packages.ps1..."
        & $ImportScript
    }
    else {
        Write-Warning "import-packages.ps1 not found at $ImportScript"
    }

    # Register kmdkuk.ahk to Task Scheduler
    $AhkRegisterScript = Join-Path ${DOTFILES_HOME} "windows\app\autohotkey\register-taskscheduler.ps1"
    if (Test-Path $AhkRegisterScript) {
        Write-Output "Running register-taskscheduler.ps1..."
        & $AhkRegisterScript
    }
    else {
        Write-Warning "register-taskscheduler.ps1 not found at $AhkRegisterScript"
    }

    # WSL + Ubuntu
    # Detailed setup (dotfiles, tools) is handled by this repo's own setup.sh,
    # cloned and run from inside Ubuntu — not duplicated here.
    Write-Output "Checking WSL Ubuntu distro..."
    $ExistingDistros = (wsl -l -q 2>$null) -join "`n"
    if ($ExistingDistros -notmatch "Ubuntu") {
        Write-Output "Installing WSL Ubuntu distro..."
        wsl --install -d Ubuntu --no-launch
        Write-Output "WSL Ubuntu installed. Launch it once to finish account setup, then inside it run:"
        Write-Output "  curl -sSLf setup.kmdk.uk | bash"
    }
    else {
        Write-Output "WSL Ubuntu distro already installed. Skipping."
    }
}
else {
    Write-Output "Skipping tool installation (NO_INSTALL=$NO_INSTALL)"
}
