#!/usr/bin/env bash
# Tests for ai/force-push-guard/force-push-guard.sh.
# Runs on Linux and macOS (bash 3.2). A fake gh stands in for the real one; nothing is pushed.
#
# usage: test-force-push-guard.sh
# The script under test runs with the same bash as this test ("$BASH").
# The small work directory is left in the system's temporary directory.
set -u

echo "test-force-push-guard: bash $BASH_VERSION ($BASH)"

repo_root=$(cd "$(dirname "$0")/.." && pwd)
guard=$repo_root/ai/force-push-guard/force-push-guard.sh
work=$(mktemp -d) || exit 1

# --- jq, reachable after HOME changes (see test-usage-guard.sh)

export AQUA_GLOBAL_CONFIG=${AQUA_GLOBAL_CONFIG:-$repo_root/.config/aquaproj-aqua/aqua.yaml}
if ! jq --version >/dev/null 2>&1; then
    export PATH="$PATH:${AQUA_ROOT_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/aquaproj-aqua}/bin"
fi
if ! jq --version >/dev/null 2>&1; then
    echo "test-force-push-guard: jq not found" >&2
    exit 1
fi
jq_bin=$(aqua which jq 2>/dev/null) || jq_bin=$(command -v jq)
mkdir -p "$work/tools" "$work/home"
ln -s "$jq_bin" "$work/tools/jq"
cat >"$work/tools/gh" <<'EOF'
#!/bin/sh
printf '%s\n' "$@" >"$FAKE_DIR/args"
[ -z "${FAKE_SLEEP:-}" ] || exec sleep "$FAKE_SLEEP"
cat "$FAKE_DIR/out"
exit "${FAKE_STATUS:-0}"
EOF
chmod +x "$work/tools/gh"

export HOME=$work/home FAKE_DIR=$work GIT_CONFIG_NOSYSTEM=1
export PATH="$work/tools:/usr/bin:/bin:/usr/sbin:/sbin"
unset FAKE_SLEEP FAKE_STATUS XDG_CONFIG_HOME XDG_DATA_HOME AQUA_ROOT_DIR CDPATH
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG_GLOBAL

# --- results

passed=0
failures=0
ok() { passed=$((passed + 1)); }
fail() {
    failures=$((failures + 1))
    printf 'FAIL: %s\n' "$1" >&2
}
# check_has NAME TEXT PART
check_has() {
    case "$2" in
        *"$3"*) ok ;;
        *) fail "$1: no \"$3\" in: $2" ;;
    esac
}
# expect NAME silent|ask COMMAND [PART OF THE REASON]
expect() {
    local out got=silent
    out=$(jq -n --arg c "$3" --arg d "$cwd" '{tool_name: "Bash", cwd: $d, tool_input: {command: $c}}' | "$BASH" "$guard")
    if [ -n "$out" ]; then
        got=$(printf '%s' "$out" | jq -r '.hookSpecificOutput | select(.hookEventName == "PreToolUse") | .permissionDecision')
    fi
    if [ "$got" = "$2" ]; then
        check_has "$1 ($3)" "$out" "${4:-}"
    else
        fail "$1: expected $2: $3 -> $out"
    fi
}

# pr AUTHOR [HEAD REPOSITORY] [DEFAULT BRANCH]: what GitHub answers
pr() {
    jq -n --arg a "$1" --arg r "${2:-R1}" --arg d "${3:-master}" '{data: {viewer: {login: "me"}, repository: {
        id: "R1", defaultBranchRef: {name: $d}, ref: {associatedPullRequests: {nodes: [
            {author: {login: $a}, headRefName: "feat", headRepository: {id: $r}}]}}}}}' >"$work/out"
}
config() { git -C "$cwd" config "$@"; }

cwd="$work/my repo"
git init -q "$cwd"
git -C "$cwd" symbolic-ref HEAD refs/heads/feat
git -C "$cwd" remote add origin https://github.com/o/r.git
mkdir "$cwd/sub"
pr me

push='git push --force-with-lease'

# --- pushes to my own open PR

while IFS= read -r command; do
    expect "own PR" silent "$command"
done <<EOF
$push
$push origin
$push origin feat
$push origin HEAD
$push origin HEAD:feat
$push origin feat:refs/heads/feat
$push=feat:0123abc --force-if-includes -u origin "feat"
git push origin feat --force-with-lease
$push 2>&1 | tail -3
$push >/dev/null 2>&1 && gh pr view
$push; git status
git -C sub push --force-with-lease
git -C "$cwd" push --force-with-lease
cd sub && $push
cd "$cwd" && git -C sub push --force-with-lease origin feat
$push # update the PR
EOF
check_has "gh arguments" "$(cat "$work/args")" "owner=o"
check_has "gh arguments" "$(cat "$work/args")" "name=r"
check_has "gh arguments" "$(cat "$work/args")" "ref=refs/heads/feat"
expect "continued line" silent 'git push \
  --force-with-lease origin feat'
for url in https://github.com/o/r https://me@github.com/o/r.git git@github.com:o/r.git ssh://git@github.com/o/r.git; do
    git -C "$cwd" remote set-url origin "$url"
    expect "URL $url" silent "$push"
done

git -C "$cwd" remote set-url origin https://example.com/x@github.com/o/r.git
expect "GitHub only in the path" ask "$push" "GitHub のリポジトリではない"
git -C "$cwd" remote set-url origin https://github.com/o/r.git
expect "spaces around a directory name" ask "cd ' sub ' && $push" "ディレクトリ"

# --- no force push

while IFS= read -r command; do
    expect "not a force push" silent "$command"
done <<'EOF'
git push origin feat
git commit -m "document git push --force-with-lease"
git commit -m 'use $(x) in git push --force-with-lease'
git log --grep=--force-with-lease && git push
git diff | grep -- "push --force-with-lease"
git stash push -m --force-with-lease
EOF

# --- other destinations

while IFS= read -r command; do
    expect "other destination" ask "$command"
done <<EOF
$push origin other
$push origin feat:other
$push origin other:feat
$push origin feat:HEAD
$push origin :feat
$push origin +feat
$push origin feat other
$push --all
$push --tags origin feat
$push --mirror
$push --delete origin feat
$push https://github.com/o/r feat
$push nowhere feat
EOF

# --- forms that are not read

while IFS= read -r command; do
    expect "unread form" ask "$command" "読み解けない"
done <<EOF
git checkout master && $push
git switch other; $push
cd sub; $push
cd sub || $push
cd - && $push
cd \$HOME && $push
cd sub & $push
$push & git checkout master
$push origin \$BRANCH
$push origin \$(git branch --show-current)
$push origin feat{,2}
$push > log.txt
($push)
echo "\$($push)"
echo \`$push\`
bash -c "$push"
FOO=bar $push
timeout 9 $push
git -c push.default=matching push --force-with-lease
git --git-dir=x push --force-with-lease
if true; then $push; fi
$push && $push origin other
$push "origin
FLAGS=--force-with-lease; git push \$FLAGS
EOF
expect "abbreviated option" ask "git push --force-wit"
expect "here-document" ask "cat <<X
don't
X
$push" "読み解けない"
expect "line after a checkout" ask "git checkout master
$push" "読み解けない"
expect "missing directory" ask "cd nowhere && $push" "ディレクトリ"

# --- git settings that change what is pushed

try_config() {
    config "$1" "$2"
    expect "$1=$2" "$3" "$push origin feat"
    config --unset-all "$1"
}
try_config push.default current silent
try_config push.default simple silent
try_config push.default upstream ask
try_config push.default matching ask
try_config remote.origin.push refs/heads/feat:refs/heads/other ask
try_config remote.origin.mirror true ask
try_config push.followTags true ask
try_config push.recurseSubmodules on-demand ask
try_config submodule.recurse true ask
try_config remote.origin.pushurl https://example.com/o/r.git ask
config --add remote.origin.pushurl https://github.com/o/r.git
config --add remote.origin.pushurl https://github.com/o/other.git
expect "two push URLs" ask "$push"
config --unset-all remote.origin.pushurl

git -C "$cwd" remote add fork https://github.com/me/fork.git
config remote.pushDefault fork
expect "push remote from the settings" silent "$push"
check_has "pushDefault followed" "$(cat "$work/args")" "name=fork"
config --unset remote.pushDefault

# --- what GitHub answers

pr someone
expect "someone else's PR" ask "$push" "PR がない"
pr me R2
expect "same name in another repository" ask "$push" "PR がない"
pr me R1 feat
expect "default branch" ask "$push" "デフォルトブランチ"
echo '{"data":{"viewer":{"login":"me"},"repository":{"id":"R1","defaultBranchRef":{"name":"master"},"ref":null}}}' >"$work/out"
expect "branch not on GitHub" ask "$push" "PR がない"
echo '{"data":{"viewer":{"login":"me"},"repository":null}}' >"$work/out"
expect "no repository" ask "$push" "調べられない"
echo 'oops' >"$work/out"
expect "broken answer" ask "$push" "調べられない"
: >"$work/out"
expect "empty answer" ask "$push" "調べられない"
pr me
export FAKE_STATUS=1
expect "gh fails" ask "$push" "gh の失敗"
unset FAKE_STATUS
start=$(date +%s)
export FAKE_SLEEP=30 FORCE_PUSH_GUARD_TIMEOUT=1
expect "gh hangs" ask "$push" "時間切れ"
unset FAKE_SLEEP FORCE_PUSH_GUARD_TIMEOUT
if [ $(($(date +%s) - start)) -le 10 ]; then ok; else fail "gh was not stopped"; fi

git -C "$cwd" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m init
git -C "$cwd" checkout -q --detach
expect "detached HEAD" ask "$push" "現在のブランチ"
cwd=$work
expect "not a repository" ask "$push" "現在のブランチ"

# --- broken input, and the hook command when the script is missing

check_has "broken input" "$(echo 'push --force-w {' | "$BASH" "$guard")" '"ask"'
hook=$(jq -r '.hooks.PreToolUse[].hooks[].command | select(contains("force-push-guard"))' "$repo_root/ai/claude-hooks.json")
check_has "missing script" "$("$BASH" -c "$hook" 2>/dev/null </dev/null | jq -r .hookSpecificOutput.permissionDecision)" ask

if [ "$failures" -gt 0 ]; then
    echo "test-force-push-guard: $passed passed, $failures failed" >&2
    exit 1
fi
echo "test-force-push-guard: $passed passed"
