#!/usr/bin/env bash
# Install the current bash by Homebrew on an Intel Mac. setup.sh does not run this, since
# Homebrew has no Intel bottles of bash and its dependencies, and builds them from source.
set -euo pipefail

if [ "$(uname)" != "Darwin" ]; then
    echo "Only for macOS." >&2
    exit 1
fi

brew=/usr/local/bin/brew
if [ -x /opt/homebrew/bin/brew ]; then
    brew=/opt/homebrew/bin/brew
elif [ ! -x "$brew" ]; then
    echo "Homebrew is not found. Run setup.sh first." >&2
    exit 1
fi

# The installer of Tailscale creates man8 as root, and brew then refuses to install any formula
for dir in "$("$brew" --prefix)"/share/man/man*; do
    if [ -d "$dir" ] && [ ! -w "$dir" ]; then
        echo "Make $dir writable for Homebrew (sudo)"
        sudo chown "$(id -un)" "$dir"
        chmod u+w "$dir"
    fi
done

echo "Install bash. On Intel this builds from source and takes long, with pauses in the output."
"$brew" install --verbose bash bash-completion@2

shell="$("$brew" --prefix)/bin/bash"
"$shell" --version | head -1
echo
echo "To make it the login shell, run:"
if ! grep -qx "$shell" /etc/shells; then
    echo "  echo $shell | sudo tee -a /etc/shells"
fi
echo "  chsh -s $shell"
