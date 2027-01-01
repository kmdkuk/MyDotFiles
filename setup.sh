#!/usr/bin/env bash

set -eux

NO_INSTALL=${NO_INSTALL:-0}

dotfiles_home=${HOME}/MyDotFiles
if [ ! -d "${dotfiles_home}" ]; then
    git clone https://github.com/kmdkuk/MyDotFiles.git "${dotfiles_home}"
else
    git -C "${dotfiles_home}" pull origin master || true
fi

: "prepare shimlink"
# Also run from the shell startup check, so that a new link arrives with a pull
bash "${dotfiles_home}/scripts/setup-links.sh"

# each OS. support macOSOS or Linux
if [ "$(uname)" == 'Darwin' ]; then
    : "macOS"
    bash "${dotfiles_home}/scripts/setup-macos.sh"
fi

: "private dotfiles (optional)"
# Private config (e.g. Claude Code skills) lives in kmdkuk/MyDotFiles-private.
# Linked only when it is cloned, so unauthenticated setup keeps working.
private_home=${HOME}/MyDotFiles-private
if [ -d "${private_home}" ]; then
    git -C "${private_home}" pull origin main || true
else
    : "skip: clone kmdkuk/MyDotFiles-private to ${private_home} to enable private config"
fi

: "AI agent rules, skills and permissions"
bash "${dotfiles_home}/scripts/setup-ai.sh"

: "install tools"
if [ "${NO_INSTALL}" = "1" ]; then
    : "Skip install tools"
    exit 0
fi
"${dotfiles_home}"/bin/install-tools

: "apply what needed jq, which install-tools may have just installed"
bash "${dotfiles_home}/scripts/setup-ai.sh"

if [ "$(uname)" == 'Darwin' ]; then
    : "apply what needed the apps that install-tools may have just installed"
    bash "${dotfiles_home}/scripts/setup-macos.sh"
fi
