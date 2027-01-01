
# Run <script> when the named trees of HEAD differ from what was distributed last.
# Keyed on the trees, not on "we just pulled": master also moves by a merge or a
# rebase done here or by an agent, and those used to be missed. Uncommitted edits
# leave the trees unchanged, so nothing half-edited is distributed.
#
# distribute_if_changed <cache file name> <script> <tree path>...
function distribute_if_changed() {
    local rev_name="$1" script="$2"
    shift 2
    local dotfiles_home="${DOTFILES_HOME:-$HOME/MyDotFiles}"
    [ -f "${dotfiles_home}/${script}" ] || return

    local path one rev=""
    for path in "$@"; do
        one="$(git -C "${dotfiles_home}" rev-parse "HEAD:${path}" 2>/dev/null)" || return
        [ -n "$one" ] || return
        if [ -n "$rev" ]; then rev="$rev $one"; else rev="$one"; fi
    done

    # A single tree keeps the plain revision, which PowerShell shares for ai/
    local cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}"
    local rev_file="$cache_dir/$rev_name"
    if [ -f "$rev_file" ] && [ "$(cat "$rev_file" 2>/dev/null)" = "$rev" ]; then
        return
    fi

    # Leave the file alone on failure, so the next shell tries again
    if bash "${dotfiles_home}/${script}"; then
        mkdir -p "$cache_dir"
        echo "$rev" >"$rev_file"
    else
        echo -e "\e[31mMyDotFiles: ${script##*/} failed. Run setup.sh manually.\e[m"
    fi
}

# Distribute ai/ to the agents, and create the symlinks of scripts/links.sh and bin/.
# Without the second one, a new command in bin/ or a new dotfile link only arrived
# on the next manual setup.sh run, long after the pull that brought it.
function ensure_distributed() {
    distribute_if_changed dotfiles_ai_rev scripts/setup-ai.sh ai
    distribute_if_changed dotfiles_links_rev scripts/setup-links.sh scripts/links.sh bin
}

# check dotfiles
function check_dirty_and_update() {
    local dotfiles_home="${DOTFILES_HOME:-$HOME/MyDotFiles}"
    [ -d "${dotfiles_home}/.git" ] || return

    # Before the dirty check: a dirty tree is no reason to keep a stale ~/.claude
    ensure_distributed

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
            else
                # Added or removed skills, links and commands need distributing
                ensure_distributed
            fi
        else
            echo -e "\e[33mMyDotFiles: origin/master has ${behind} new commit(s); not pulling on branch ${branch}.\e[m"
        fi
    fi
}
