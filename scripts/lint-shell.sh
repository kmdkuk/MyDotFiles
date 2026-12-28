#!/usr/bin/env bash
# Run shellcheck on the repo's bash scripts (shellcheck does not support zsh).
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

files=()
while IFS= read -r file; do
    files+=("$file")
done < <(find . \( -name .git -o -name node_modules -o -name .orca-task -o -path ./shell/zsh \) -prune \
    -o -type f \( -name '*.sh' -o -name '*.bash' \) -print | sort)

shebang_re='^#!.*[/ ](ba)?sh$'
for file in bin/*; do
    [ -f "$file" ] || continue
    line=""
    IFS= read -r line <"$file" || true
    if [[ "$line" =~ $shebang_re ]]; then
        files+=("$file")
    fi
done
files+=(home/.bashrc home/.bash_profile)

if ! command -v shellcheck >/dev/null 2>&1; then
    echo "lint-shell: shellcheck not found" >&2
    exit 1
fi

shellcheck "${files[@]}"
