# Login shells, which macOS terminals start, read this file and not ~/.bashrc.
# Bash skips ~/.profile when this file exists.
# shellcheck source=/dev/null
if [ -f "$HOME/.profile" ]; then . "$HOME/.profile"; fi
# shellcheck source=/dev/null
if [ -f "$HOME/.bashrc" ]; then . "$HOME/.bashrc"; fi
