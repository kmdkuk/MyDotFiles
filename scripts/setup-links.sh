#!/usr/bin/env bash
# Create the symlinks in $HOME: the manifest in scripts/links.sh and the commands in bin/.
# Shared by setup.sh and the shell startup check (ensure_links_distributed in
# shell/functions/dotfiles.sh), so that a new link or a new command in bin/
# arrives with a plain pull instead of needing a manual setup.sh run.
# Runs on Linux and macOS (bash 3.2).
#
# usage: setup-links.sh [--home DIR]
#   --home DIR  link into DIR instead of $HOME (for testing)
set -eu

home_dir=$HOME
while [ $# -gt 0 ]; do
    case "$1" in
        --home)
            [ $# -ge 2 ] || { echo "setup-links: --home needs a directory" >&2; exit 2; }
            home_dir=$2
            shift
            ;;
        *) echo "usage: setup-links.sh [--home DIR]" >&2; exit 2 ;;
    esac
    shift
done

dotfiles_home=$(cd "$(dirname "$0")/.." && pwd)
home_dir=$(cd "$home_dir" && pwd)

function add-link() {
    if [ -z "${1:-}" ] || [ -z "${2:-}" ]; then
        echo "setup-links: invalid args 1: ${1:-}, 2: ${2:-}" >&2
        exit 1
    fi
    mkdir -p "$(dirname "${home_dir}/${2}")"
    # ln would create the link inside an existing directory, so move it aside
    if [ -d "${home_dir}/${2}" ] && [ ! -L "${home_dir}/${2}" ]; then
        mv "${home_dir}/${2}" "${home_dir}/${2}.backup-$(date +%Y%m%d%H%M%S)"
    fi
    ln -sfn "${dotfiles_home}/${1}" "${home_dir}/${2}"
}

function add-links() {
    # takes link entries ("src:dest") as positional args, not an array name,
    # since macOS's default /bin/bash (3.2) doesn't support `local -n`.
    local entry src dest
    for entry in "$@"; do
        src="${entry%%:*}"
        dest="${entry#*:}"
        add-link "$src" "$dest"
    done
}

# shellcheck source=links.sh
source "${dotfiles_home}/scripts/links.sh"

add-links "${DOTFILES_LINKS[@]}"

# each OS. support macOS or Linux
if [ "$(uname)" == 'Darwin' ]; then
    add-links "${DOTFILES_LINKS_DARWIN[@]}"
fi
if [ "$(uname -s)" == 'Linux' ]; then
    add-links "${DOTFILES_LINKS_LINUX[@]}"
fi

# Commands in bin/. install-tools is left out: setup.sh runs it, it is not a command.
# Use a glob instead of ls command substitution for safety.
for b in "${dotfiles_home}"/bin/*; do
    filename=$(basename "$b")
    if [ "$filename" == "install-tools" ]; then continue; fi
    add-link "bin/$filename" "bin/$filename"
done
