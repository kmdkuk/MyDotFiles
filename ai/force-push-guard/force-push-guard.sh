#!/usr/bin/env bash
# Claude Code PreToolUse hook for Bash: ask before "git push --force-with-lease",
# unless it only updates the current branch and that branch has my own open PR.
# Runs on Linux and macOS (bash 3.2, BSD tools).
#
# usage: force-push-guard.sh < hook-input.json
#
# Prints an "ask" decision, or nothing to leave the call to the normal permission flow
# (never "allow"). Whatever cannot be read or looked up is asked about.
# No "set -e": every path must end in a decision. The hook command turns a non-zero exit into "ask".

# Fixed strings only: the reason goes into JSON without escaping.
ask() {
    printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":"force push の確認: %s"}}\n' "$1"
    exit 0
}

# Hooks run in a shell that has not read .bashrc, so find jq and gh the way setup-ai.sh does.
setup_path() {
    export AQUA_GLOBAL_CONFIG="${AQUA_GLOBAL_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/aquaproj-aqua/aqua.yaml}"
    export PATH="$PATH:${AQUA_ROOT_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/aquaproj-aqua}/bin"
}

# Read a shell command and print one of:
#   none   no force push in it
#   ask    there may be one, in a form that is not read here
#   push   followed by "cd DIR", "C DIR" (git -C) and "arg WORD" lines
# Only `cd DIR && ... git [-C DIR]... push ARGS` is read as a push. What comes before the
# push could change the branch, so nothing else is accepted there; what comes after cannot.
# shellcheck disable=SC2016 # awk program; quotes and $ are meant for awk, not the shell
parse_awk='
function add(ch) { w = w ch; inw = 1 }
function end_word() {
  if (!inw) return
  nw[ns]++; word[ns, nw[ns]] = w; odd[ns, nw[ns]] = bad
  w = ""; inw = 0; bad = 0
}
function end_segment(o) { end_word(); op[ns] = o; ns++; nw[ns] = 0 }
function count(str,   n) { n = 0; while (match(str, /--force-w/)) { n++; str = substr(str, RSTART + 1) } return n }
# Position of the git subcommand in segment k, or 0. Sets plain when only -C came before it.
function subcommand(k,   j) {
  plain = 1
  if (word[k, 1] != "git" || odd[k, 1]) return 0
  for (j = 2; j <= nw[k]; j++) {
    if (word[k, j] == "-C") { j++; continue }
    if (word[k, j] == "-c") { plain = 0; j++; continue }
    if (substr(word[k, j], 1, 1) == "-") { plain = 0; continue }
    if (odd[k, j]) return 0
    return j
  }
  return 0
}
function parse(   n, i, c, d, rest) {
  n = length(s); i = 1; q = ""
  while (i <= n) {
    c = substr(s, i, 1); d = substr(s, i + 1, 1)
    if (q == "\047") { if (c == q) q = ""; else add(c); i++; continue }
    if (q == "\"") {
      if (c == "\\") { bad = 1; add(d); i += 2; continue }
      if (c == "`" || (c == "$" && d == "(")) nested = 1
      if (c == "`" || c == "$") bad = 1
      if (c == q) q = ""; else add(c)
      i++; continue
    }
    if (c == "\\" && d == "\n") { i += 2; continue }
    if (c == "\\") { bad = 1; add(d); i += 2; continue }
    if (c == "\047" || c == "\"") { q = c; inw = 1; i++; continue }
    if (c == " " || c == "\t") { end_word(); i++; continue }
    if (c == "#" && !inw) { while (i <= n && substr(s, i, 1) != "\n") i++; continue }
    if (!inw) {
      rest = substr(s, i)
      if (match(rest, /^(2>&1|[12&]?>>?[ \t]*\/dev\/null)/) &&
          (RLENGTH == length(rest) || substr(rest, RLENGTH + 1, 1) ~ /[ \t\n;|&)]/)) { i += RLENGTH; continue }
    }
    if (c == "<" && d == "<") nested = 1
    if ((c == "&" || c == "|") && d == c) { end_segment(c c); i += 2; continue }
    if (c == "\n" || c == ";" || c == "|" || c == "&" || c == "(" || c == ")") { end_segment(c); i++; continue }
    if (c ~ /[`$<>*?{}~!]/ || c == "[" || c == "]") bad = 1
    if (c == "`") nested = 1
    add(c); i++
  }
  end_segment("end")
}
function decide(   k, j, p, m, target, inside) {
  if (q != "") return "ask"
  target = -1
  for (k = 0; k < ns; k++) {
    m = 0
    for (j = 1; j <= nw[k]; j++) m += count(word[k, j])
    if (!m) continue
    p = subcommand(k)
    if (p && word[k, p] == "push") {
      if (target >= 0 || !plain) return "ask"
      target = k; inside = m
    } else if (!((p && plain) || word[k, 1] ~ /^(gh|grep|rg)$/)) return "ask"
  }
  # Text in $(...), backquotes and here-documents is not read.
  if (nested && count(s) != inside + 0) return "ask"
  if (target < 0) return "none"
  if (op[target] !~ /^(end|&&|[|][|]|;|[|]|\n)$/) return "ask"
  out = "push"
  for (k = 0; k < target; k++) {
    if (nw[k] == 0 && op[k] == "\n") continue
    if (nw[k] != 2 || word[k, 1] != "cd" || op[k] != "&&" || !usable_dir(k, 2)) return "ask"
    out = out "\ncd " word[k, 2]
  }
  p = subcommand(target)
  for (j = 2; j < p; j += 2) {
    if (!usable_dir(target, j + 1)) return "ask"
    out = out "\nC " word[target, j + 1]
  }
  for (j = p + 1; j <= nw[target]; j++) {
    if (odd[target, j] || word[target, j] !~ /^[A-Za-z0-9._\/:=@+-]+$/) return "ask"
    out = out "\narg " word[target, j]
  }
  return out
}
function usable_dir(k, j) { return !odd[k, j] && word[k, j] != "" && word[k, j] !~ /^-/ && word[k, j] !~ /\n/ }
{ s = s $0 "\n" }
END { ns = 0; nw[0] = 0; parse(); print decide() }
'

# macOS has no timeout(1). The output goes to a file, so nothing waits on a leftover child.
run_with_timeout() {
    local secs="$1" pid watcher status
    shift
    "$@" &
    pid=$!
    (
        sleep "$secs" &
        spid=$!
        trap 'kill "$spid" 2>/dev/null; exit 0' TERM
        wait "$spid"
        kill -KILL "$pid" 2>/dev/null
    ) </dev/null >/dev/null 2>&1 &
    watcher=$!
    wait "$pid"
    status=$?
    kill -TERM "$watcher" 2>/dev/null
    wait "$watcher" 2>/dev/null
    return "$status"
}

# The remote "git push" uses when none is given.
default_remote() {
    local name
    for name in "branch.$branch.pushRemote" remote.pushDefault "branch.$branch.remote"; do
        git config --get "$name" && return
    done
    if [ "$(git remote | wc -l)" -eq 1 ]; then git remote; else echo origin; fi
}

main() {
    local input fields cwd="" command="" parsed line kind value
    local branch remote="" refspec="" positional=0 src dst url slug response facts
    input=$(cat)
    # Most calls end here, before any other program runs.
    case "$input" in
        *--force-w*) ;;
        *) return 0 ;;
    esac
    case "$input" in
        *push*) ;;
        *) return 0 ;;
    esac
    setup_path

    fields=$(printf '%s' "$input" | jq -r '@sh "cwd=\(.cwd) command=\(.tool_input.command)"') || ask "コマンドを読めない"
    eval "$fields" || ask "コマンドを読めない"

    parsed=$(printf '%s\n' "$command" | LC_ALL=C awk "$parse_awk") || ask "コマンドを読めない"
    case "$parsed" in
        none) return 0 ;;
        push*) ;;
        *) ask "コマンドの形を読み解けない（git push を単独で実行すると判定できる）" ;;
    esac

    cd "$cwd" || ask "作業ディレクトリに入れない"
    # Split by hand: read would trim spaces at the ends of a directory name.
    while IFS= read -r line; do
        kind=${line%% *}
        value=${line#* }
        case "$kind" in
            push) ;;
            cd) CDPATH='' cd -- "$value" >/dev/null || ask "作業ディレクトリに入れない" ;;
            C) CDPATH='' cd -P -- "$value" >/dev/null || ask "作業ディレクトリに入れない" ;;
            arg)
                case "$value" in
                    --force-with-lease | --force-with-lease=* | --force-if-includes) ;;
                    -u | --set-upstream | -v | --verbose | -q | --quiet | --progress | --no-progress | --porcelain) ;;
                    -*) ask "判定の対象外のオプションがある" ;;
                    *)
                        positional=$((positional + 1))
                        case "$positional" in
                            1) remote=$value ;;
                            2) refspec=$value ;;
                            *) ask "push 先が 1 つではない" ;;
                        esac
                        ;;
                esac
                ;;
            *) ask "コマンドを読めない" ;;
        esac
    done <<EOT
$parsed
EOT

    branch=$(git symbolic-ref --quiet --short HEAD) || ask "現在のブランチが分からない"
    [ -n "$remote" ] || remote=$(default_remote)

    if [ -n "$refspec" ]; then
        src=${refspec%%:*}
        dst=${refspec#*:}
        [ "$src" != HEAD ] || src=$branch
        [ "$dst" != HEAD ] || [ "$refspec" != HEAD ] || dst=$branch
        if [ "${src#refs/heads/}" != "$branch" ] || [ "${dst#refs/heads/}" != "$branch" ]; then
            ask "push 先が現在のブランチではない"
        fi
    fi

    # Settings that send the push to another branch, or push more than the branch.
    case "$(git config --get push.default)" in
        '' | simple | current) ;;
        *) ask "push.default の設定で push 先が変わりうる" ;;
    esac
    if [ -n "$(git config --get-all "remote.$remote.push")" ] ||
        [ -n "$(git config --get "remote.$remote.mirror")" ]; then
        ask "remote の設定で push 先が変わりうる"
    fi
    if [ "$(git config --type=bool --get push.followTags)" = true ] ||
        [ "$(git config --type=bool --get submodule.recurse)" = true ]; then
        ask "設定により、ブランチ以外も push されうる"
    fi
    case "$(git config --get push.recurseSubmodules)" in
        '' | no | false | check) ;;
        *) ask "設定により、ブランチ以外も push されうる" ;;
    esac

    # More than one push URL gives more than one line, which no pattern below accepts.
    url=$(git remote get-url --push --all "$remote") || ask "push 先のリポジトリが分からない"
    case "$url" in
        https://github.com/*) slug=${url#https://github.com/} ;;
        # "@github.com" in the path of another host
        https://*[/?#]*@github.com/*) ask "push 先が GitHub のリポジトリではない" ;;
        https://*@github.com/*) slug=${url#https://*@github.com/} ;;
        ssh://git@github.com/*) slug=${url#ssh://git@github.com/} ;;
        git@github.com:*) slug=${url#git@github.com:} ;;
        *) ask "push 先が GitHub のリポジトリではない" ;;
    esac
    slug=${slug%/}
    slug=${slug%.git}
    case "$slug" in
        */*/* | /* | */ | *[!A-Za-z0-9._/-]*) ask "push 先のリポジトリが分からない" ;;
        */*) ;;
        *) ask "push 先のリポジトリが分からない" ;;
    esac

    response=$(mktemp) || ask "PR を調べられない"
    # shellcheck disable=SC2064 # expand now: response is local
    trap "rm -f '$response'" EXIT
    # associatedPullRequests on a ref lists the PRs whose head is that ref, forks included.
    # shellcheck disable=SC2016 # GraphQL variables
    run_with_timeout "${FORCE_PUSH_GUARD_TIMEOUT:-8}" gh api graphql --hostname github.com \
        -f owner="${slug%/*}" -f name="${slug#*/}" -f ref="refs/heads/$branch" -f query='
        query($owner: String!, $name: String!, $ref: String!) {
          viewer { login }
          repository(owner: $owner, name: $name) {
            id
            defaultBranchRef { name }
            ref(qualifiedName: $ref) {
              associatedPullRequests(states: OPEN, first: 50) {
                nodes { author { login } headRefName headRepository { id } }
              }
            }
          }
        }' >"$response" </dev/null || ask "PR を調べられない（gh の失敗か時間切れ）"
    # shellcheck disable=SC2016 # jq variables
    facts=$(jq -r --arg branch "$branch" '
        .data.viewer.login as $me
        | .data.repository as $repo
        | if ($me | type) != "string" or ($repo.defaultBranchRef.name | type) != "string" then "unknown"
          elif $repo.defaultBranchRef.name == $branch then "default"
          elif any($repo.ref.associatedPullRequests.nodes[]?;
                   .author.login == $me and .headRefName == $branch and .headRepository.id == $repo.id) then "mine"
          else "no-pr" end' "$response") || ask "PR を調べられない"
    case "$facts" in
        mine) return 0 ;;
        default) ask "デフォルトブランチへの push" ;;
        no-pr) ask "このブランチに自分の open な PR がない" ;;
        *) ask "PR を調べられない" ;;
    esac
}

main 2>/dev/null
exit 0
