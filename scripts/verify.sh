#!/usr/bin/env bash
set -e

echo "Starting verification..."

dotfiles_home="${HOME}/MyDotFiles"
# shellcheck source=links.sh
source "${dotfiles_home}/scripts/links.sh"

# 1. Check Symlinks
echo "Checking symlinks..."
LINKS=()
for entry in "${DOTFILES_LINKS[@]}"; do
    LINKS+=("${HOME}/${entry#*:}")
done
if [ "$(uname)" == 'Darwin' ]; then
    for entry in "${DOTFILES_LINKS_DARWIN[@]}"; do
        LINKS+=("${HOME}/${entry#*:}")
    done
else
    for entry in "${DOTFILES_LINKS_LINUX[@]}"; do
        LINKS+=("${HOME}/${entry#*:}")
    done
fi

for link in "${LINKS[@]}"; do
    if [ -L "$link" ]; then
        echo "OK: $link is a symlink"
    else
        echo "ERROR: $link is NOT a symlink"
        exit 1
    fi
done


# 2. Check Shell Loading (Bash)
echo "Checking bash loading..."
# Run bash with FORCE_LOAD=1 to bypass interactive check
if ! load_output="$(FORCE_LOAD=1 bash -c "source $HOME/.bashrc && echo 'Bash loaded successfully'" 2>&1)"; then
    echo "ERROR: Failed to load .bashrc"
    echo "$load_output"
    exit 1
fi
echo "OK: Bash loaded successfully"

# 3. Check Environment Variables
echo "Checking environment variables..."
# Capture env
ENV_OUTPUT=$(FORCE_LOAD=1 bash -c "source $HOME/.bashrc && env")

if echo "$ENV_OUTPUT" | grep -q "GOPATH="; then
    echo "OK: GOPATH is set"
else
    echo "ERROR: GOPATH is not set"
    exit 1
fi

if echo "$ENV_OUTPUT" | grep -q "DOTFILES_ROOT="; then
    echo "OK: DOTFILES_ROOT is set"
else
    echo "ERROR: DOTFILES_ROOT is not set"
    exit 1
fi

# 4. Check Functions
echo "Checking functions..."
if FORCE_LOAD=1 bash -c "source $HOME/.bashrc && type ghq-cd" > /dev/null 2>&1; then
    echo "OK: ghq-cd function exists"
else
    echo "ERROR: ghq-cd function missing"
    exit 1
fi

# 5. Check AI agent files
echo "Checking AI agent files..."
# Loaded into every session, so keep it short (see ai/README.md)
rules_lines=$(wc -l <"${dotfiles_home}/ai/AGENTS.md")
if [ "$rules_lines" -gt 40 ]; then
    echo "ERROR: ai/AGENTS.md has ${rules_lines} lines (max 40)"
    exit 1
fi
echo "OK: ai/AGENTS.md is short enough"

if bash "${dotfiles_home}/scripts/setup-ai.sh" --check; then
    echo "OK: AI agent files are in place"
else
    echo "ERROR: AI agent files are out of date"
    exit 1
fi

# On macOS, /bin/bash is 3.2, which the scripts must support; "bash" on PATH may be newer.
test_bash=bash
if [ "$(uname)" == 'Darwin' ]; then
    test_bash=/bin/bash
fi
if "$test_bash" "${dotfiles_home}/scripts/test-usage-guard.sh"; then
    echo "OK: usage guard tests passed"
else
    echo "ERROR: usage guard tests failed"
    exit 1
fi

if "$test_bash" "${dotfiles_home}/scripts/test-force-push-guard.sh"; then
    echo "OK: force push guard tests passed"
else
    echo "ERROR: force push guard tests failed"
    exit 1
fi

# 6. Lint shell scripts
echo "Checking shell scripts..."
if [ "${NO_INSTALL:-0}" = "1" ]; then
    # CI sets NO_INSTALL=1 and runs the pinned shellcheck in its own job.
    echo "SKIP: shellcheck (NO_INSTALL=1)"
elif command -v shellcheck >/dev/null 2>&1; then
    if "$test_bash" "${dotfiles_home}/scripts/lint-shell.sh"; then
        echo "OK: shellcheck passed"
    else
        echo "ERROR: shellcheck found problems"
        exit 1
    fi
else
    echo "ERROR: shellcheck is not installed; run bin/install-tools"
    exit 1
fi

echo "Verification passed!"
