
# check dotfiles
function check_dirty_and_update() {
    local dotfiles_home="${DOTFILES_HOME:-$HOME/MyDotFiles}"
    [ -d "${dotfiles_home}/.git" ] || return

    local dirty
    dirty="$(git -C "${dotfiles_home}" status --porcelain 2>/dev/null)"
    if [ -n "$dirty" ]; then
        echo -e "\e[36m=== DOTFILES IS DIRTY ===\e[m"
        echo -e "\e[33mThe dotfiles have been changed.\e[m"
        echo -e "\e[36m=========================\e[m"
        return
    fi

    # Fetch at most once per interval (cache file shared with PowerShell)
    local cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}"
    local last_fetch_file="$cache_dir/dotfiles_last_fetch"
    local current_time
    current_time=$(date +%s)
    local fetch_interval=${DOTFILES_FETCH_INTERVAL:-300} # Default 5 minutes
    local last_fetch=0
    if [ -f "$last_fetch_file" ]; then
        last_fetch=$(cat "$last_fetch_file")
        [[ "$last_fetch" =~ ^[0-9]+$ ]] || last_fetch=0
    fi
    if [ $((current_time - last_fetch)) -ge "$fetch_interval" ]; then
        git -C "${dotfiles_home}" fetch origin >/dev/null 2>&1
        mkdir -p "$cache_dir"
        echo "$current_time" >"$last_fetch_file"
    fi

    # Compare with origin/master even when the fetch was skipped:
    # origin/master may already be ahead from an earlier fetch
    local counts ahead behind branch
    counts="$(git -C "${dotfiles_home}" rev-list --left-right --count HEAD...origin/master 2>/dev/null)" || return
    read -r ahead behind <<<"$counts"
    branch="$(git -C "${dotfiles_home}" rev-parse --abbrev-ref HEAD 2>/dev/null)"

    if [ "$ahead" -gt 0 ]; then
        echo -e "\e[33mMyDotFiles: ${ahead} commit(s) not in origin/master (branch: ${branch}).\e[m"
    fi
    if [ "$behind" -gt 0 ]; then
        if [ "$branch" = "master" ] && [ "$ahead" -eq 0 ]; then
            echo "found MyDotFiles updated (${behind} commit(s))"
            echo "git -C ${dotfiles_home} pull --ff-only origin master"
            if ! git -C "${dotfiles_home}" pull --ff-only origin master >/dev/null 2>&1; then
                echo -e "\e[31mMyDotFiles: pull failed. Run it manually.\e[m"
            elif [ -f "${dotfiles_home}/scripts/setup-ai.sh" ]; then
                # Added or removed skills need new links
                bash "${dotfiles_home}/scripts/setup-ai.sh" ||
                    echo -e "\e[31mMyDotFiles: setup-ai failed. Run setup.sh manually.\e[m"
            fi
        else
            echo -e "\e[33mMyDotFiles: origin/master has ${behind} new commit(s); not pulling on branch ${branch}.\e[m"
        fi
    fi
}
