#!/usr/bin/env bash
# Distribute ai/ to the AI agents: symlinks from ai/links.txt and Claude Code permissions, env and hooks.
# Runs on Linux, macOS (bash 3.2) and Windows (Git Bash).
#
# usage: setup-ai.sh [--check] [--home DIR]
#   --check     report differences without changing anything (exit 1 when there are any)
#   --home DIR  distribute into DIR instead of $HOME (for testing)
set -euo pipefail

check=0
home_dir=$HOME
while [ $# -gt 0 ]; do
    case "$1" in
        --check) check=1 ;;
        --home)
            [ $# -ge 2 ] || { echo "setup-ai: --home needs a directory" >&2; exit 2; }
            home_dir=$2
            shift
            ;;
        *) echo "usage: setup-ai.sh [--check] [--home DIR]" >&2; exit 2 ;;
    esac
    shift
done

repo_root=$(cd "$(dirname "$0")/.." && pwd)
ai_dir=$repo_root/ai
home_dir=$(cd "$home_dir" && pwd)
private_root=$home_dir/MyDotFiles-private
private_skills=$private_root/.claude/skills
timestamp=$(date +%Y%m%d%H%M%S)

is_windows=0
case "$(uname -s)" in
    MINGW* | MSYS* | CYGWIN*)
        is_windows=1
        # Without this, ln -s silently copies instead of linking.
        export MSYS=winsymlinks:nativestrict CYGWIN=winsymlinks:nativestrict
        ;;
esac

drift=0
report() {
    drift=1
    echo "setup-ai: $*"
}

# --- jq and settings.json are checked first, so a broken file stops us before any change

# Also needed when jq is already on PATH as an aqua proxy.
export AQUA_GLOBAL_CONFIG=${AQUA_GLOBAL_CONFIG:-$repo_root/.config/aquaproj-aqua/aqua.yaml}
if ! command -v jq >/dev/null 2>&1; then
    export PATH="$PATH:${AQUA_ROOT_DIR:-$HOME/.local/share/aquaproj-aqua}/bin:$HOME/AppData/Local/aquaproj-aqua/bin"
fi
has_jq=0
if jq --version >/dev/null 2>&1; then
    has_jq=1
fi

settings=$home_dir/.claude/settings.json
state=$home_dir/.claude/.dotfiles-permissions.json
source_permissions=$ai_dir/claude-permissions.json
source_no_hooks=$ai_dir/claude-permissions-no-hooks.json
source_hooks=$ai_dir/claude-hooks.json
source_env=$ai_dir/claude-env.json

if [ "$has_jq" = 1 ]; then
    for f in "$source_permissions" "$source_no_hooks" "$source_hooks" "$source_env" "$settings" "$state"; do
        [ -s "$f" ] || continue
        if ! jq empty "$f" >/dev/null 2>&1; then
            echo "setup-ai: invalid JSON, nothing changed: $f" >&2
            exit 1
        fi
    done
fi

# --- desired links: "source<TAB>destination" per line

desired=""
is_desired() {
    case "
$desired" in *"	$1
"*) return 0 ;; esac
    return 1
}
add_desired() {
    local src="$1" dest="$2"
    if is_desired "$dest"; then
        echo "setup-ai: two sources for $dest" >&2
        exit 1
    fi
    desired="$desired$src	$dest
"
}

while IFS= read -r line || [ -n "$line" ]; do
    line=${line%$'\r'}
    case "$line" in '' | '#'*) continue ;; esac
    src=${line%%:*}
    dst=${line#*:}
    case "$src" in
        @private/*)
            base=$private_skills
            rel=${src#@private/}
            ;;
        *)
            base=$ai_dir
            rel=$src
            ;;
    esac
    case "$rel" in
        '*' | *'/*')
            for dir in "$base/${rel%\*}"*/; do
                [ -f "${dir}SKILL.md" ] || continue
                dir=${dir%/}
                add_desired "$dir" "$home_dir/$dst${dir##*/}"
            done
            ;;
        *)
            if [ ! -e "$base/$rel" ]; then
                # The private repo is optional; everything under ai/ must exist.
                [ "$base" = "$private_skills" ] && continue
                echo "setup-ai: missing source $base/$rel" >&2
                exit 1
            fi
            case "$dst" in */) dst=$dst${rel##*/} ;; esac
            add_desired "$base/$rel" "$home_dir/$dst"
            ;;
    esac
done <"$ai_dir/links.txt"

# --- links pointing into the dotfiles that are no longer wanted

is_ours() {
    case "$1" in
        "$repo_root"/* | "$private_root"/* | "$home_dir"/MyDotFiles/* | "$home_dir"/MyDotFiles-private/*) return 0 ;;
    esac
    return 1
}

stale=""
for dir in .claude .claude/skills .gemini .gemini/config .gemini/config/skills .codex; do
    # A linked directory is handled as an entry of its parent; do not look inside it.
    if [ ! -d "$home_dir/$dir" ] || [ -L "$home_dir/$dir" ]; then
        continue
    fi
    for entry in "$home_dir/$dir"/* "$home_dir/$dir"/.[!.]*; do
        [ -L "$entry" ] || continue
        is_ours "$(readlink "$entry")" || continue
        is_desired "$entry" && continue
        stale="$stale$entry
"
    done
done

# True when a directory above $1 is a link that is about to be removed.
under_stale() {
    local dir="${1%/*}"
    while [ "$dir" != "$home_dir" ] && [ -n "$dir" ]; do
        case "
$stale" in *"
$dir
"*) return 0 ;; esac
        dir=${dir%/*}
    done
    return 1
}

missing=""
while IFS='	' read -r src dest; do
    [ -n "$dest" ] || continue
    if [ -L "$dest" ] && [ "$dest" -ef "$src" ]; then
        continue
    fi
    # dest is the source itself, reached through a linked parent that stays.
    # Replacing it would move the real files away and link them to themselves.
    if [ ! -L "$dest" ] && [ "$dest" -ef "$src" ] && ! under_stale "$dest"; then
        echo "setup-ai: $dest is $src reached through a linked directory, nothing changed. Remove that link and run again." >&2
        exit 1
    fi
    missing="$missing$src	$dest
"
done <<EOF
$desired
EOF

# --- apply links

# Make sure links can be created before removing any existing one. Without them
# the links are left as they are, but permissions are still applied.
links_failed=0
if [ "$check" = 0 ] && [ -n "$missing" ] && [ "$is_windows" = 1 ]; then
    probe=$(mktemp -d)
    : >"$probe/target"
    if ! ln -s "$probe/target" "$probe/link" 2>/dev/null; then
        links_failed=1
        echo "setup-ai: cannot create symlinks, links left unchanged. Run setup.ps1 as administrator." >&2
    fi
    rm -rf "$probe"
fi

if [ "$check" = 1 ]; then
    while IFS= read -r entry; do
        [ -n "$entry" ] && report "stale link: $entry"
    done <<EOF
$stale
EOF
    while IFS='	' read -r src dest; do
        [ -n "$dest" ] && report "not linked: $dest -> $src"
    done <<EOF
$missing
EOF
elif [ "$links_failed" = 0 ]; then
    while IFS= read -r entry; do
        [ -n "$entry" ] || continue
        rm "$entry"
        echo "setup-ai: removed old link $entry"
    done <<EOF
$stale
EOF

    while IFS='	' read -r src dest; do
        [ -n "$dest" ] || continue
        mkdir -p "$(dirname "$dest")"
        if [ -L "$dest" ] && is_ours "$(readlink "$dest")"; then
            rm "$dest"
        elif [ -e "$dest" ] || [ -L "$dest" ]; then
            backup=$dest.bak-$timestamp
            # A backup left inside a skills directory would load as a second skill.
            case "${dest%/*}" in
                */skills) backup=${dest%/*}.bak-$timestamp/${dest##*/} ;;
            esac
            mkdir -p "${backup%/*}"
            mv "$dest" "$backup"
            echo "setup-ai: moved existing $dest -> $backup"
        fi
        ln -s "$src" "$dest"
        echo "setup-ai: linked $dest"
    done <<EOF
$missing
EOF
fi

# --- an earlier hand-written skills.json would register obsidian-log twice

skills_json=$home_dir/.gemini/config/skills.json
if [ "$has_jq" = 1 ] && [ "$links_failed" = 0 ] && [ -f "$skills_json" ] &&
    is_desired "$home_dir/.gemini/config/skills/obsidian-log" &&
    jq -e '. == {"entries":[{"path":"~/.claude/skills","include_only":["obsidian-log"]}]}' "$skills_json" >/dev/null 2>&1; then
    if [ "$check" = 1 ]; then
        report "duplicate registration: $skills_json"
    else
        mv "$skills_json" "$skills_json.bak-$timestamp"
        echo "setup-ai: retired $skills_json"
    fi
fi

# --- Claude Code permissions, env and hooks
# Add what is missing, drop what we added earlier and have since removed from ai/,
# and leave the user's own entries alone (Orca's hooks included). The state file records what we added.
# An env value or defaultMode the user set to something else is kept.
# Hooks are not merged on Windows: how a bash hook runs there is not checked yet.
# claude-permissions-no-hooks.json has the rules that a hook replaces elsewhere.

if [ "$has_jq" = 0 ]; then
    echo "setup-ai: jq not found, skipped Claude Code permissions" >&2
    # Unverified is not the same as up to date.
    if [ "$check" = 1 ]; then
        report "permissions not checked"
    fi
else
    json_input() {
        if [ -s "$1" ]; then echo "$1"; else echo /dev/null; fi
    }
    merged=$(jq -n \
        --slurpfile cur "$(json_input "$settings")" \
        --slurpfile base "$source_permissions" \
        --slurpfile nsrc "$(json_input "$source_no_hooks")" \
        --slurpfile hsrc "$(json_input "$source_hooks")" \
        --slurpfile esrc "$(json_input "$source_env")" \
        --slurpfile prev "$(json_input "$state")" \
        --argjson windows "$is_windows" '
        ($cur[0] // {}) as $cur
        | [$base[0]
           | if $windows == 1 then
               reduce ("deny", "ask") as $key (.;
                 .permissions[$key] = (.permissions[$key] // []) + (($nsrc[0] // {}).permissions[$key] // []))
             else . end] as $src
        | reduce ("deny", "ask") as $key ({settings: $cur, state: {permissions: {}}};
            ($cur.permissions[$key] // []) as $c
            | ($src[0].permissions[$key] // []) as $s
            | (($prev[0] // {}).permissions[$key] // []) as $p
            | ($c - ($p - $s)) as $kept
            | ($s - $kept) as $added
            | .settings.permissions[$key] = $kept + $added
            | .state.permissions[$key] = (($p - ($p - $s)) + $added | unique)
          )
        | $src[0].permissions.defaultMode as $s
        | ($prev[0] // {}).permissions.defaultMode as $p
        | .settings.permissions.defaultMode as $c
        | if $c != null and $c != $p then .
          elif $s == null then del(.settings.permissions.defaultMode)
          else .settings.permissions.defaultMode = $s | .state.permissions.defaultMode = $s
          end
        | (((($esrc[0] // {}).env // {}) | keys) + ((($prev[0] // {}).env // {}) | keys) | unique) as $names
        | reduce $names[] as $name (.;
            (($esrc[0] // {}).env // {})[$name] as $s
            | ((($prev[0] // {}).env // {})[$name]) as $p
            | (($cur.env // {})[$name]) as $c
            | if $c != null and $c != $p then .
              elif $s == null then del(.settings.env[$name])
              else .settings.env[$name] = $s | .state.env[$name] = $s
              end)
        | if .settings.env == {} then del(.settings.env) else . end
        | if $windows == 1 then
            # Keep the record so a later run on another OS still knows what we added.
            if ($prev[0] // {}).hooks != null then .state.hooks = $prev[0].hooks else . end
          else
            . as $merged
            | ((($hsrc[0] // {}).hooks // {}) | keys) + ((($prev[0] // {}).hooks // {}) | keys) | unique
            | reduce .[] as $event ($merged;
                (($cur.hooks // {})[$event] // []) as $c
                | ((($hsrc[0] // {}).hooks // {})[$event] // []) as $s
                | ((($prev[0] // {}).hooks // {})[$event] // []) as $p
                | ($c - ($p - $s)) as $kept
                | ($s - $kept) as $added
                | ($kept + $added) as $new
                | (($p - ($p - $s)) + $added | unique) as $recorded
                | if $new == [] then del(.settings.hooks[$event]) else .settings.hooks[$event] = $new end
                | if $recorded == [] then del(.state.hooks[$event]) else .state.hooks[$event] = $recorded end)
            | if .settings.hooks == {} then del(.settings.hooks) else . end
            | if .state.hooks == {} then del(.state.hooks) else . end
          end' | tr -d '\r')

    # A mode chosen by hand wins, like the other entries, but say so: it is easy to forget.
    kept_mode=$(printf '%s' "$merged" | jq -r --slurpfile src "$source_permissions" '
        .settings.permissions.defaultMode as $c
        | $src[0].permissions.defaultMode as $s
        | if $s != null and $c != $s then "\($c) (ai/ has \($s))" else empty end' | tr -d '\r')
    if [ -n "$kept_mode" ]; then
        echo "setup-ai: kept your permissions.defaultMode: $kept_mode"
    fi
    kept_env=$(printf '%s' "$merged" | jq -r --slurpfile src "$(json_input "$source_env")" '
        (.settings.env // {}) as $c
        | ($src[0] // {}).env // {}
        | to_entries[]
        | select($c[.key] != null and $c[.key] != .value)
        | "setup-ai: kept your env.\(.key): \($c[.key]) (ai/ has \(.value))"' | tr -d '\r')
    if [ -n "$kept_env" ]; then
        printf '%s\n' "$kept_env"
    fi

    write_json() {
        local file="$1" content="$2"
        if [ -s "$file" ] &&
            [ "$(jq -S -c . "$file" | tr -d '\r')" = "$(printf '%s' "$content" | jq -S -c . | tr -d '\r')" ]; then
            return 0
        fi
        if [ "$check" = 1 ]; then
            report "permissions differ: $file"
            return 0
        fi
        mkdir -p "$(dirname "$file")"
        if [ "$file" = "$settings" ] && [ -f "$file" ]; then
            cp -p "$file" "$file.bak-$timestamp"
        fi
        printf '%s\n' "$content" >"$file"
        echo "setup-ai: updated $file"
    }

    write_json "$settings" "$(printf '%s' "$merged" | jq .settings | tr -d '\r')"
    write_json "$state" "$(printf '%s' "$merged" | jq .state | tr -d '\r')"
fi

if [ "$links_failed" = 1 ] || { [ "$check" = 1 ] && [ "$drift" = 1 ]; }; then
    exit 1
fi

