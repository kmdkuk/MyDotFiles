# CLI tools are managed by aqua (.config/aquaproj-aqua/aqua.yaml).
# Only what aqua cannot install goes here.
# Not on Intel: bash and coreutils have no bottles there, and brew would build
# gettext, cmake and openssl from source before it installs any app.
if Hardware::CPU.arm?
  brew "bash"
  brew "bash-completion@2"
  brew "coreutils"
  brew "gnu-sed"
end
cask "1password"
cask "claude"
cask "discord"
cask "docker-desktop"
cask "font-hackgen-nerd"
cask "google-chrome"
cask "google-japanese-ime"
cask "karabiner-elements"
cask "notion"
cask "obsidian"
cask "raycast"
cask "spotify"
cask "steam"
# The full name, since plain "orca" is another app
cask "stablyai/orca/orca"
cask "tabby"
cask "tailscale-app"
cask "tripmode"
cask "visual-studio-code"
