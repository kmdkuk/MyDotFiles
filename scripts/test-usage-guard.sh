#!/usr/bin/env bash
# Tests for ai/usage-guard/usage-guard.sh and the hook merge in scripts/setup-ai.sh.
# Runs on Linux and macOS (bash 3.2). Fake claude and agy stand in for the real CLIs.
#
# usage: test-usage-guard.sh
# The scripts under test run with the same bash as this test ("$BASH"), so running it
# with /bin/bash on macOS tests bash 3.2.
set -u

echo "test-usage-guard: bash $BASH_VERSION ($BASH)"

repo_root=$(cd "$(dirname "$0")/.." && pwd)
guard=$repo_root/ai/usage-guard/usage-guard.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# --- jq, reachable after HOME changes

export AQUA_GLOBAL_CONFIG=${AQUA_GLOBAL_CONFIG:-$repo_root/.config/aquaproj-aqua/aqua.yaml}
aqua_root=${AQUA_ROOT_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/aquaproj-aqua}
if ! jq --version >/dev/null 2>&1; then
    export PATH="$PATH:$aqua_root/bin:$HOME/AppData/Local/aquaproj-aqua/bin"
fi
if ! jq --version >/dev/null 2>&1; then
    echo "test-usage-guard: jq not found" >&2
    exit 1
fi
# An aqua proxy needs aqua on PATH, which the cases leave out; use the real binary.
jq_bin=$(aqua which jq 2>/dev/null) || jq_bin=$(command -v jq)
tools=$work/tools
mkdir -p "$tools"
ln -s "$jq_bin" "$tools/jq"

# The fake CLI records its arguments, environment and calls, then prints $FAKE_DIR/<name>.out.
cat >"$work/fake" <<'EOF'
#!/bin/sh
log=$FAKE_DIR/$(basename "$0")
printf '%s\n' "$@" >"$log.args"
env | grep -E '^(ORCA_|CLAUDE)' >"$log.env"
echo call >>"$log.calls"
if [ -n "${FAKE_SLEEP:-}" ]; then
    # Stop the sleep too when the guard times us out.
    sleep "$FAKE_SLEEP" &
    spid=$!
    trap 'kill "$spid" 2>/dev/null; exit 143' TERM
    wait "$spid"
fi
cat "$log.out" 2>/dev/null
EOF
chmod +x "$work/fake"

export TZ=UTC
now=2000000000
unset USAGE_GUARD USAGE_GUARD_TIMEOUT FAKE_SLEEP XDG_CONFIG_HOME XDG_DATA_HOME

# --- results

passed=0
failures=""
ok() { passed=$((passed + 1)); }
fail() {
    failures="$failures  $1
"
    echo "FAIL: $1" >&2
}
# check NAME COMMAND...: the case passes when the command succeeds.
check() {
    local name="$1"
    shift
    if "$@"; then ok; else fail "$name"; fi
}
eq() {
    [ "$1" = "$2" ] && return 0
    printf '  expected: %s\n  actual:   %s\n' "$2" "$1" >&2
    return 1
}
has() { case "$1" in *"$2"*) return 0 ;; esac; return 1; }
calls() { if [ -f "$FAKE_DIR/$1.calls" ]; then wc -l <"$FAKE_DIR/$1.calls" | tr -d ' '; else echo 0; fi; }
elapsed() { echo $(($(date +%s) - start)); }

# wait_until SECONDS COMMAND...: poll until the command succeeds.
wait_until() {
    local n="$(($1 * 5))"
    shift
    while [ "$n" -gt 0 ]; do
        "$@" && return 0
        sleep 0.2
        n=$((n - 1))
    done
    return 1
}

# --- one isolated environment per case

new_env() {
    T=$(mktemp -d "$work/case.XXXXXX")
    export HOME=$T/home XDG_CACHE_HOME=$T/cache CLAUDE_CONFIG_DIR=$T/claude FAKE_DIR=$T/fake
    mkdir -p "$HOME" "$CLAUDE_CONFIG_DIR" "$FAKE_DIR" "$T/bin"
    export PATH="$T/bin:$tools:/usr/bin:/bin:/usr/sbin:/sbin"
    export USAGE_GUARD_NOW=$now
    unset USAGE_GUARD USAGE_GUARD_TIMEOUT FAKE_SLEEP
    cache=$XDG_CACHE_HOME/agent-usage
    key=$(printf '%s' "$CLAUDE_CONFIG_DIR" | cksum | awk '{print $1}')
    claude_cache=$cache/claude-$key.json
    agy_cache=$cache/antigravity.json
    claude_lock=$cache/.refresh-claude-$key.lock
    claude_attempt=$cache/.refresh-claude-$key.attempt
}
with_fake() {
    local name
    for name in "$@"; do
        cp "$work/fake" "$T/bin/$name"
    done
}

claude_text='You are currently using your subscription to power your Claude Code usage

Current session: 16% used · 52m of 5h · resets Dec 20, 4:30pm (Asia/Tokyo)
Current week (all models): 3% used · day 1 of 7 · resets Dec 27, 10am (Asia/Tokyo)

What'\''s contributing to your usage?
...'
claude_says() {
    jq -n --arg r "$1" '{type: "result", is_error: false, num_turns: 0, result: $r}' >"$FAKE_DIR/claude.out"
}
agy_json='{"status":"SUCCESS","command":{"name":"usage","data":{"groups":[
  {"name":"Gemini Models","buckets":[
    {"id":"gemini-weekly","window":"weekly","remaining_fraction":0.8434185981750488,"reset_time":"2026-12-26T09:58:49Z"},
    {"id":"gemini-5h","window":"5h","remaining_fraction":0.9699333310127258,"reset_time":"2026-12-20T07:51:06Z"}]},
  {"name":"Claude and GPT models","buckets":[
    {"id":"3p-weekly","window":"weekly","remaining_fraction":1},
    {"id":"3p-5h","window":"5h","remaining_fraction":1}]}]}}}'

# put_claude 5H 7D [AGE]: write the Claude cache; "-" leaves a window out.
put_claude() {
    mkdir -p "$cache"
    jq -n --argjson at "$((now - ${3:-0}))" --arg f "$1" --arg s "$2" '
        {config_dir: "x", updated_at: $at}
        + (if $f == "-" then {} else {five_hour: {used_percentage: ($f | tonumber), resets: "Dec 20, 4:30pm (Asia/Tokyo)"}} end)
        + (if $s == "-" then {} else {seven_day: {used_percentage: ($s | tonumber), resets: "Dec 27, 10am (Asia/Tokyo)"}} end)' >"$claude_cache"
}
# put_agy GEMINI_5H GEMINI_7D CLAUDE_GPT_5H CLAUDE_GPT_7D [AGE]
put_agy() {
    mkdir -p "$cache"
    jq -n --argjson now "$now" --argjson at "$((now - ${5:-0}))" \
        --argjson g5 "$1" --argjson g7 "$2" --argjson p5 "$3" --argjson p7 "$4" '
        {updated_at: $at,
         gemini: {five_hour: {used_percentage: $g5, resets_at: ($now + 3600)},
                  seven_day: {used_percentage: $g7, resets_at: ($now + 7 * 86400)}},
         claude_gpt: {five_hour: {used_percentage: $p5}, seven_day: {used_percentage: $p7}}}' >"$agy_cache"
}

guard_status() { "$BASH" "$guard" status; }
stage() { guard_status | head -n 1; }
cache_value() { jq -c "$2" "$1" 2>/dev/null; }

hook() { printf '%s' "$1" | "$BASH" "$guard" pre-tool-use; }
bash_call() { jq -cn --arg c "$1" '{tool_name: "Bash", tool_input: {command: $c}}'; }
file_call() { jq -cn --arg t "$1" --arg p "$2" '{tool_name: $t, tool_input: {file_path: $p}}'; }
agent_call='{"tool_name":"Agent","tool_input":{"prompt":"x"}}'

# deny NAME INPUT [TEXT]: the hook denies, and the reason has TEXT.
deny() {
    local out rc
    out=$(hook "$2")
    rc=$?
    if [ "$rc" = 0 ] &&
        printf '%s' "$out" | jq -e '.hookSpecificOutput.hookEventName == "PreToolUse" and .hookSpecificOutput.permissionDecision == "deny"' >/dev/null 2>&1 &&
        { [ -z "${3:-}" ] || has "$out" "$3"; }; then
        ok
    else
        fail "$1"
        echo "  exit $rc, output: $out" >&2
    fi
}
# allow NAME INPUT: the hook prints nothing and exits 0.
allow() {
    local out rc
    out=$(hook "$2")
    rc=$?
    if [ "$rc" = 0 ] && [ -z "$out" ]; then
        ok
    else
        fail "$1"
        echo "  exit $rc, output: $out" >&2
    fi
}
reason() { hook "$1" | jq -r '.hookSpecificOutput.permissionDecisionReason'; }

# ============ refresh

# 1
new_env
with_fake claude
claude_says "$claude_text"
"$BASH" "$guard" refresh claude
check "1 claude refresh" eq "$(cache_value "$claude_cache" '[.updated_at, .five_hour, .seven_day]')" \
    '[2000000000,{"used_percentage":16,"resets":"Dec 20, 4:30pm (Asia/Tokyo)","resets_at":2000014880},{"used_percentage":3,"resets":"Dec 27, 10am (Asia/Tokyo)","day":1}]'

# 2
new_env
with_fake claude
claude_says "$claude_text"
ORCA_PANE_KEY=x CLAUDECODE=1 CLAUDE_CODE_SESSION_ID=x "$BASH" "$guard" refresh claude
check "2 claude arguments" eq "$(tr '\n' ' ' <"$FAKE_DIR/claude.args")" \
    '-p /usage --no-session-persistence --settings {"disableAllHooks":true} --output-format json '
# shellcheck disable=SC2016 # expanded later by eval
check "2 parent session variables removed" eval '! grep -Eq "^(ORCA_PANE_KEY|CLAUDECODE|CLAUDE_CODE_SESSION_ID)=" "$FAKE_DIR/claude.env"'
check "2 CLAUDE_CONFIG_DIR kept" grep -q "^CLAUDE_CONFIG_DIR=$CLAUDE_CONFIG_DIR\$" "$FAKE_DIR/claude.env"

# 3
new_env
with_fake claude
claude_says 'Current session: 79.9% used · resets Dec 20, 4:30pm (Asia/Tokyo)'
"$BASH" "$guard" refresh claude
check "3 decimal percentage" eq "$(cache_value "$claude_cache" '.five_hour.used_percentage')" 79.9

# 4
new_env
with_fake claude
claude_says 'Current session: 16% used · 52m of 5h · resets Dec 20, 4:30pm (Asia/Tokyo)'
"$BASH" "$guard" refresh claude
check "4 only the 5h line" eq "$(cache_value "$claude_cache" '[has("five_hour"), has("seven_day")]')" '[true,false]'
put_claude 1 1
before=$(cat "$claude_cache")
claude_says 'nothing here'
"$BASH" "$guard" refresh claude
check "4 no usage lines keeps the cache" eq "$(cat "$claude_cache")" "$before"
jq -n --arg r "$claude_text" '{is_error: true, result: $r}' >"$FAKE_DIR/claude.out"
"$BASH" "$guard" refresh claude
check "4 is_error keeps the cache" eq "$(cat "$claude_cache")" "$before"
echo 'not json' >"$FAKE_DIR/claude.out"
"$BASH" "$guard" refresh claude
check "4 not JSON keeps the cache" eq "$(cat "$claude_cache")" "$before"

# 5
new_env
with_fake claude
claude_says "$claude_text"
"$BASH" "$guard" refresh claude
CLAUDE_CONFIG_DIR=$CLAUDE_CONFIG_DIR/ "$BASH" "$guard" refresh claude
# shellcheck disable=SC2010 # cache file names are generated by the guard and have no special characters
check "5 trailing slash is the same account" eq "$(ls "$cache" | grep -c '^claude-.*\.json$')" 1
CLAUDE_CONFIG_DIR=$T/other "$BASH" "$guard" refresh claude
# shellcheck disable=SC2010 # cache file names are generated by the guard and have no special characters
check "5 another config dir is another cache" eq "$(ls "$cache" | grep -c '^claude-.*\.json$')" 2

# 6
new_env
with_fake agy
printf '%s\n' "$agy_json" >"$FAKE_DIR/agy.out"
"$BASH" "$guard" refresh antigravity
check "6 antigravity arguments" eq "$(tr '\n' ' ' <"$FAKE_DIR/agy.args")" 'usage --json '
check "6 antigravity refresh" eq "$(cache_value "$agy_cache" '
    (.gemini.five_hour.used_percentage - 3.0 | fabs) < 0.01
    and .gemini.five_hour.resets_at == ("2026-12-20T07:51:06Z" | fromdateiso8601)
    and (.gemini.seven_day.used_percentage - 15.66 | fabs) < 0.01
    and .claude_gpt.five_hour.used_percentage == 0
    and .claude_gpt.five_hour.resets_at == null
    and .updated_at == 2000000000')" true

# 7
new_env
with_fake agy
put_agy 1 1 1 1
before=$(cat "$agy_cache")
echo '{"status":"ERROR"}' >"$FAKE_DIR/agy.out"
"$BASH" "$guard" refresh antigravity
check "7 antigravity failure keeps the cache" eq "$(cat "$agy_cache")" "$before"

# 8
new_env
put_claude 1 1
before=$(cat "$claude_cache")
"$BASH" "$guard" refresh
check "8 missing CLIs are not an error" eq "$?" 0
check "8 missing CLIs keep the cache" eq "$(cat "$claude_cache")" "$before"
check "8 no antigravity cache" test ! -e "$agy_cache"

# 9
new_env
with_fake claude
claude_says "$claude_text"
start=$(date +%s)
FAKE_SLEEP=10 USAGE_GUARD_TIMEOUT=2 "$BASH" "$guard" refresh claude
check "9 timeout returns" test "$(elapsed)" -le 5
check "9 timeout keeps the cache" test ! -e "$claude_cache"
start=$(date +%s)
USAGE_GUARD_TIMEOUT=5 "$BASH" "$guard" refresh claude
check "9 quick command does not wait for the watcher" test "$(elapsed)" -le 2
check "9 quick command writes the cache" test -s "$claude_cache"

# 9a
new_env
with_fake claude
claude_says "$(printf 'Current session: 16%% used · 52m of 5h  \r\nCurrent week (all models): 3%% used · resets Dec 27, 10am (Asia/Tokyo) \r\n')"
"$BASH" "$guard" refresh claude
check "9a no resets" eq "$(cache_value "$claude_cache" '[.five_hour, .seven_day.resets]')" \
    '[{"used_percentage":16,"resets":null,"resets_at":2000014880},"Dec 27, 10am (Asia/Tokyo)"]'

# 9b
new_env
with_fake agy
echo '{"status":"SUCCESS","command":{"data":{"groups":[{"buckets":[
  {"id":"gemini-5h","remaining_fraction":null,"reset_time":"2026-12-20T07:51:06Z"},
  {"id":"gemini-weekly","remaining_fraction":0.5,"reset_time":""},
  {"id":"3p-5h","remaining_fraction":0.25,"reset_time":"2026-12-20T07:51:06.123Z"}]}]}}}' >"$FAKE_DIR/agy.out"
"$BASH" "$guard" refresh antigravity
check "9b null fraction skipped, empty reset_time" eq "$(cache_value "$agy_cache" '[.gemini, .claude_gpt.five_hour]')" \
    "[{\"seven_day\":{\"used_percentage\":50,\"resets_at\":null}},{\"used_percentage\":75,\"resets_at\":$(jq -n '"2026-12-20T07:51:06Z" | fromdateiso8601')}]"

# ============ status

# 10
new_env
for pair in "74.9 0 ok" "75 0 low" "0 69.9 ok" "0 70 low" "89.9 0 low" "90 0 no-new-work" "0 84.9 low" "0 85 no-new-work" \
    "94.9 0 no-new-work" "95 0 stop" "0 94.9 no-new-work" "0 95 stop"; do
    # shellcheck disable=SC2086 # split the pair into positional parameters
    set -- $pair
    put_claude "$1" "$2"
    check "10 stage 5h $1 7d $2" eq "$(stage)" "claude: $3"
done

# 11
new_env
put_claude 99 99 901
check "11 old cache is unknown" eq "$(stage)" "claude: unknown"
with_fake agy
mkdir -p "$cache"
jq -n --argjson now "$now" '{updated_at: $now,
    gemini: {five_hour: {used_percentage: 99, resets_at: $now}, seven_day: {used_percentage: 10}}}' >"$agy_cache"
check "11 passed reset is unknown" eq "$(guard_status | sed -n '4,5p')" "antigravity-gemini: ok
  5h: unknown"
check "11 status does not refresh a new cache" eq "$(calls agy)" 0

# 12
new_env
with_fake claude
claude_says "$claude_text"
put_claude 10 10 300
guard_status >/dev/null
check "12 new cache, no CLI call" eq "$(calls claude)" 0
put_claude 10 10 301
guard_status >/dev/null
check "12 old cache, CLI called" eq "$(calls claude)" 1

# 13
new_env
with_fake claude
claude_says "$claude_text"
mkdir -p "$cache"
echo '{' >"$claude_cache"
check "13 broken cache is refreshed" eq "$(stage)" "claude: ok"
echo '{' >"$claude_cache"
echo 'broken' >"$FAKE_DIR/claude.out"
check "13 broken cache and failed refresh" eq "$(stage)" "claude: unknown"

# 14
new_env
with_fake agy
put_claude 63 20 120
put_agy 3.0 15.66 0 0
expected="claude: ok
  5h: 63% · resets Dec 20, 4:30pm (Asia/Tokyo) · updated 2m ago
  7d: 20% · resets Dec 27, 10am (Asia/Tokyo) · updated 2m ago
antigravity-gemini: ok
  5h: 3% · resets 05/18 04:33 · updated 0m ago
  7d: 16% · resets 05/25 03:33 · updated 0m ago
antigravity-claude-gpt: ok
  5h: 0% · updated 0m ago
  7d: 0% · updated 0m ago
cache: $cache"
check "14 status output" eq "$(guard_status)" "$expected"
touch "$cache/disabled"
check "14 status when disabled" eq "$(guard_status | tail -n 2)" "guard: disabled
cache: $cache"
rm -f "$cache/disabled"
rm -f "$T/bin/agy"
check "14 no agy is unknown" eq "$(guard_status | sed -n '4,5p;7p')" "antigravity-gemini: unknown
  5h: unknown
antigravity-claude-gpt: unknown"

# ============ pre-tool-use

# 15
new_env
put_claude 92 10
put_agy 0 0 0 0
deny "15 worktree create" "$(bash_call 'orca worktree create --name x')" "Claude の利用枠の残りが少ない"
deny "15 worker-start after cd" "$(bash_call 'cd /x && orca orchestration worker-start --agent claude --spec-file a')"
deny "15 worker-start without --agent" "$(bash_call 'orca orchestration worker-start --spec-file a')"
deny "15 --agent=claude" "$(bash_call 'orca orchestration worker-start --agent=claude --spec-file a')"
deny "15 orca by path" "$(bash_call '/home/u/.orca/cli/bin/orca worktree create')"
deny "15 Agent" "$agent_call"
allow "15 Edit" "$(file_call Edit /r/a.txt)"
allow "15 git commit" "$(bash_call 'git commit -m x')"
allow "15 worktree list" "$(bash_call 'orca worktree list')"
allow "15 antigravity ok" "$(bash_call 'orca orchestration worker-start --agent antigravity --model gemini-4-neon')"
allow "15 codex" "$(bash_call 'orca orchestration worker-start --agent codex')"
check "15 reason" eq "$(reason "$agent_call")" \
    "Claude の利用枠の残りが少ない（5h 92%）。新しい作業（worktree、Claude のワーカー、サブエージェント）は始めない。今の作業を区切りまで進め、枠のリセット（5h: Dec 20, 4:30pm (Asia/Tokyo)）をユーザーに伝える。Antigravity のワーカーを Claude のモデル（claude-opus-5-5）で動かす手がある（枠は別、今 5h 0%・7d 0%）。止めるのをやめるかはユーザーが決める（agent-usage disable claude 5h）。"

# 16
deny "16 chained commands" "$(bash_call 'orca orchestration worker-start --agent antigravity --spec-file a && orca orchestration worker-start --agent claude --spec-file b')"

# 17
new_env
put_claude 10 10
put_agy 91 10 0 0
deny "17 gemini" "$(bash_call 'orca orchestration worker-start --agent antigravity --model gemini-4-neon')" "Antigravity（Gemini）"
deny "17 antigravity without --model" "$(bash_call 'orca orchestration worker-start --agent=antigravity')"
allow "17 claude-gpt ok" "$(bash_call "orca orchestration worker-start --agent 'antigravity' --model claude-opus-5-5")"
allow "17 claude" "$(bash_call 'orca orchestration worker-start --agent claude')"
allow "17 Edit" "$(file_call Edit /r/a.txt)"
check "17 reason" eq "$(reason "$(bash_call 'orca orchestration worker-start --agent antigravity')")" \
    "Antigravity（Gemini） の利用枠の残りが少ない（5h 91%）。Antigravity のワーカーは起動しない。リセット（5h: 05/18 04:33）を待つか、ほかの手段にするかをユーザーに聞く。止めるのをやめるかはユーザーが決める（agent-usage disable antigravity 5h）。"

# 18
new_env
put_claude 96 10
put_agy 0 0 0 0
deny "18 Edit" "$(file_call Edit /r/a.txt)" "Claude の利用枠がほぼ尽きた"
allow "18 handoff note" "$(file_call Write /r/.handoff/20261220-1500.md)"
allow "18 relative handoff note" "$(file_call Write .handoff/20261220-1500.md)"
deny "18 MultiEdit" "$(file_call MultiEdit /r/a.txt)"
deny "18 NotebookEdit" '{"tool_name":"NotebookEdit","tool_input":{"notebook_path":"/r/a.ipynb"}}'
deny "18 git -C commit" "$(bash_call 'git -C /r commit -m x')"
deny "18 git with options and assignment" "$(bash_call 'FOO=1 git --no-pager -C /r commit -m x')"
deny "18 worktree create" "$(bash_call 'orca worktree create')" "Claude の利用枠がほぼ尽きた"
allow "18 git push" "$(bash_call 'git push')"
allow "18 git status" "$(bash_call 'git status')"
check "18 reason" eq "$(reason "$(file_call Edit /r/a.txt)")" \
    "Claude の利用枠がほぼ尽きた（5h 96%）。編集・コミット・新しい作業は止める。handoff スキルで引き継ぎメモ（.handoff/）を書き、push 済みかどうかとリセット（5h: Dec 20, 4:30pm (Asia/Tokyo)）をユーザーに伝えて区切る。再開はリセットの後。Antigravity のワーカーを Claude のモデル（claude-opus-5-5）で動かす手がある（枠は別、今 5h 0%・7d 0%）。止めるのをやめるかはユーザーが決める（agent-usage disable claude 5h）。"

# 19
allow "19 echo" "$(bash_call 'echo "git commit"')"
allow "19 rg" "$(bash_call 'rg "orca worktree create" .')"
allow "19 git log --grep" "$(bash_call 'git log --grep=commit')"
allow "19 quoted body" "$(bash_call "orca orchestration send --to dispatch:x --body 'git commit を止めて'")"
allow "19 comment" "$(bash_call '# note; git commit
ls')"
deny "19 quote inside a comment" "$(bash_call "# don't skip
git commit -m x")"

# 20
new_env
put_claude - 86
put_agy 0 0 0 0
check "20 only 7d" eq "$(reason "$agent_call" | sed 's/。.*//')" "Claude の利用枠の残りが少ない（7d 86%）"
check "20 only 7d reset" has "$(reason "$agent_call")" "リセット（7d: Dec 27, 10am (Asia/Tokyo)）"
put_claude 92 86
check "20 both windows" has "$(reason "$agent_call")" "（5h 92%・7d 86%）"
check "20 both resets" has "$(reason "$agent_call")" "（5h: Dec 20, 4:30pm (Asia/Tokyo)、7d: Dec 27, 10am (Asia/Tokyo)）"
put_claude 10 10
jq -n --argjson now "$now" '{updated_at: $now,
    gemini: {five_hour: {used_percentage: 99, resets_at: $now}, seven_day: {used_percentage: 86, resets_at: ($now + 2 * 86400)}}}' >"$agy_cache"
check "20 passed 5h reset leaves 7d" eq "$(reason "$(bash_call 'orca orchestration worker-start --agent antigravity')" | sed 's/。.*//')" \
    "Antigravity（Gemini） の利用枠の残りが少ない（7d 86%）"

# 20a
new_env
put_claude 10 10
put_agy 0 0 91 0
deny "20a claude-gpt" "$(bash_call 'orca orchestration worker-start --agent antigravity --model claude-opus-5-5')" "Antigravity（Claude/GPT）"
allow "20a gemini ok" "$(bash_call 'orca orchestration worker-start --agent antigravity --model gemini-4-neon')"
allow "20a upper case" "$(bash_call 'orca orchestration worker-start --agent Antigravity --model Gemini-4-Neon')"

# 20b
new_env
put_claude 96 10
deny "20b quoted path" "$(bash_call 'git -C "/path/with spaces/repo" commit -m x')"
put_claude 92 10
deny "20b --agent inside a quoted value" "$(bash_call 'orca orchestration worker-start --spec "use --agent antigravity" --worktree current')"

# 20c
new_env
put_claude 96 10
put_agy 0 0 0 0
allow "20c antigravity while Claude stops" "$(bash_call 'orca orchestration worker-start --agent antigravity --model gemini-4-neon')"

# 21
new_env
allow "21 no cache" "$agent_call"
put_claude 10 10
allow "21 ok" "$agent_call"
put_claude 99 99 901
allow "21 unknown" "$agent_call"

# 22
new_env
put_claude 96 99
touch "$cache/disabled"
allow "22 disabled file" "$(file_call Edit /r/a.txt)"
rm -f "$cache/disabled"
export USAGE_GUARD=off
allow "22 USAGE_GUARD=off" "$(file_call Edit /r/a.txt)"
unset USAGE_GUARD

# 23
allow "23 broken stdin" '{"tool_name":'
echo '{' >"$claude_cache"
allow "23 broken cache" "$(file_call Edit /r/a.txt)"

# 24
new_env
put_claude 96 10
check "24 deny output" eq "$(hook "$agent_call" | jq -c '.hookSpecificOutput | [.hookEventName, .permissionDecision]')" '["PreToolUse","deny"]'

# 25
new_env
with_fake claude
claude_says "$claude_text"
put_claude 10 10 400
start=$(date +%s)
out=$(FAKE_SLEEP=4 hook "$(bash_call 'git status')")
check "25 hook does not wait for the refresh" test "$(elapsed)" -le 2
refreshed() { [ "$(cache_value "$claude_cache" .updated_at)" = "$now" ] && [ ! -d "$claude_lock" ]; }
check "25 background refresh" wait_until 10 refreshed
check "25 CLI called once" eq "$(calls claude)" 1

# 25a
new_env
with_fake claude
claude_says "$claude_text"
put_claude 10 10 400
mkdir -p "$claude_lock"
echo "$now" >"$claude_lock/ts"
hook "$(bash_call 'git status')" >/dev/null
sleep 1
check "25a new lock, no refresh" eq "$(calls claude)" 0
echo "$((now - 121))" >"$claude_lock/ts"
hook "$(bash_call 'git status')" >/dev/null
check "25a stale lock, refresh" wait_until 10 refreshed

# 25b
new_env
with_fake claude
echo 'broken' >"$FAKE_DIR/claude.out"
put_claude 10 10 400
hook "$(bash_call 'git status')" >/dev/null
called_once() { [ "$(calls claude)" = 1 ] && [ ! -d "$claude_lock" ]; }
check "25b first refresh" wait_until 10 called_once
hook "$(bash_call 'git status')" >/dev/null
sleep 1
check "25b recent attempt, no refresh" eq "$(calls claude)" 1
echo "$((now - 301))" >"$claude_attempt"
hook "$(bash_call 'git status')" >/dev/null
called_twice() { [ "$(calls claude)" = 2 ] && [ ! -d "$claude_lock" ]; }
check "25b old attempt, refresh" wait_until 10 called_twice

# 25c
new_env
with_fake claude
claude_says "$claude_text"
put_claude 10 10 400
touch "$cache/disabled"
hook "$(bash_call 'git status')" >/dev/null
sleep 1
check "25c disabled, no refresh" eq "$(calls claude)" 0
new_env
put_claude 10 10 400
hook "$(bash_call 'git status')" >/dev/null
sleep 1
check "25c no CLI, no refresh" test ! -e "$claude_attempt"

# ============ reset times, pace, disabled.json, agent-usage

# 41: the elapsed time of 5h and the day of 7d
new_env
with_fake claude
# parsed TEXT_5H TEXT_7D: refresh and print [resets_at - now, day], null for a missing key.
parsed() {
    claude_says "$(printf 'Current session: 16%% used%s\nCurrent week (all models): 3%% used%s\n' "$1" "$2")"
    "$BASH" "$guard" refresh claude
    cache_value "$claude_cache" "[(.five_hour.resets_at | if . == null then . else . - $now end), .seven_day.day]"
}
check "41 minutes" eq "$(parsed ' · 52m of 5h · resets x' ' · day 1 of 7 · resets y')" '[14880,1]'
check "41 hours and minutes, day 7" eq "$(parsed ' · 3h 38m of 5h' ' · day 7 of 7')" '[4920,7]'
check "41 hours only" eq "$(parsed ' · 4h of 5h · resets x' ' · resets y')" '[3600,null]'
check "41 no time" eq "$(parsed ' · resets x' '')" '[null,null]'
check "41 6h of 5h, day 9" eq "$(parsed ' · 6h of 5h' ' · day 9 of 7')" '[null,null]'
check "41 day 0, no number" eq "$(parsed ' ·  of 5h' ' · day 0 of 7')" '[null,null]'
check "41 just over 5h" eq "$(parsed ' · 5h 1m of 5h' ' · day 1 of 70')" '[null,null]'

# put_times 5H 7D LEFT_5H DAY: a Claude cache with reset times; "-" leaves the time out.
put_times() {
    mkdir -p "$cache"
    jq -n --argjson now "$now" --argjson f "$1" --argjson s "$2" --arg left "$3" --arg day "$4" '
        {updated_at: $now,
         five_hour: ({used_percentage: $f}
                     + (if $left == "-" then {} else {resets_at: ($now + ($left | tonumber))} end)),
         seven_day: ({used_percentage: $s}
                     + (if $day == "-" then {} else {day: ($day | tonumber)} end))}' >"$claude_cache"
}
edit_call=$(file_call Edit /r/a.txt)

# 42: a window that resets soon does not stop
new_env
put_times 0 99 - 7
allow "42 7d day 7" "$edit_call"
check "42 status" eq "$(guard_status | sed -n '1p;3p')" "claude: ok
  7d: 99% · updated 0m ago · resets soon, use it up"
put_times 0 99 - 6
deny "42 7d day 6" "$edit_call" "7d 99%"
put_times 99 0 1799 -
allow "42 5h 1799s left" "$edit_call"
put_times 99 0 1800 -
deny "42 5h 1800s left" "$edit_call" "5h 99%"
put_times 99 0 - -
deny "42 unknown 5h time" "$edit_call" "5h 99%"
put_times 0 99 - -
deny "42 unknown 7d time" "$edit_call" "7d 99%"
put_times 0 99 - 9
deny "42 day out of range" "$edit_call" "7d 99%"
put_times 96 99 - 7
deny "42 7d used up, 5h stops" "$edit_call" "再開はリセットの後。7d はもうすぐリセットなので使い切ってよい。止めるのをやめるかはユーザーが決める（agent-usage disable claude 5h）。"
put_times 96 10 - 7
# shellcheck disable=SC2016 # expanded later by eval
check "42 no use-up text for a low window" eval '! has "$(reason "$edit_call")" "使い切ってよい"'

# put_agy_left 5H 7D LEFT_5H LEFT_7D: both Antigravity pools with reset times
put_agy_left() {
    mkdir -p "$cache"
    jq -n --argjson now "$now" --argjson f "$1" --argjson s "$2" --argjson lf "$3" --argjson ls "$4" '
        {five_hour: {used_percentage: $f, resets_at: ($now + $lf)},
         seven_day: {used_percentage: $s, resets_at: ($now + $ls)}} as $g
        | {updated_at: $now, gemini: $g, claude_gpt: $g}' >"$agy_cache"
}
gemini_call=$(bash_call 'orca orchestration worker-start --agent antigravity --model gemini-4-neon')
cgpt_call=$(bash_call 'orca orchestration worker-start --agent antigravity --model claude-opus-5-5')

# 43
new_env
put_agy_left 99 99 1799 86399
allow "43 antigravity resets soon" "$gemini_call"
put_agy_left 99 0 1800 86399
deny "43 antigravity 5h 1800s" "$gemini_call" "5h 99%"
put_agy_left 0 99 1799 86400
deny "43 antigravity 7d one day left" "$gemini_call" "7d 99%"

# 44: pace
new_env
put_times 92 60 - 3
check "44 status" eq "$(guard_status | sed -n '3p')" "  7d: 60% · updated 0m ago · pace: runs out in ~2d, resets in ~4d"
check "44 reason" eq "$(reason "$agent_call")" \
    "Claude の利用枠の残りが少ない（5h 92%）。新しい作業（worktree、Claude のワーカー、サブエージェント）は始めない。今の作業を区切りまで進め、枠のリセット（不明）をユーザーに伝える。7d はこのペースだと約 2 日で尽きる見込み（リセットまで約 4 日）。止めるのをやめるかはユーザーが決める（agent-usage disable claude 5h）。"
put_times 0 60 - 3
allow "44 pace alone does not stop" "$agent_call"
# pace_of 7D DAY: the pace part of the status line
pace_of() {
    put_times 0 "$1" - "$2"
    guard_status | sed -n '3p' | sed 's/^.*updated 0m ago//'
}
check "44 within the pace" eq "$(pace_of 10 1)" ""
check "44 100%" eq "$(pace_of 100 3)" " · pace: runs out in ~0d, resets in ~4d"
check "44 decimal" eq "$(pace_of 70 4)" " · pace: runs out in ~1.7d, resets in ~3d"
check "44 equal after rounding" eq "$(pace_of 50.1 3.5)" ""
check "44 use up" eq "$(pace_of 99 7)" " · resets soon, use it up"
# agy_pace_of 7D SECONDS_LEFT: the same for the Gemini line, without the reset time
with_fake agy
agy_pace_of() {
    put_agy_left 0 "$1" 3600 "$2"
    guard_status | sed -n '6p' | sed 's/ · resets .* · updated 0m ago//'
}
check "44 nothing elapsed" eq "$(agy_pace_of 50 $((7 * 86400)))" "  7d: 50%"
check "44 under 10%" eq "$(agy_pace_of 9.9 $((13 * 43200)))" "  7d: 10%"
check "44 10%" eq "$(agy_pace_of 10 $((13 * 43200)))" "  7d: 10% · pace: runs out in ~4.5d, resets in ~6.5d"
put_times 0 60 - 3
echo '{"claude":{"7d":true}}' >"$cache/disabled.json"
check "44 off" eq "$(guard_status | sed -n '3p')" "  7d: 60% · updated 0m ago · off"

# 45: disabled.json
new_env
put_times 0 99 - -
put_agy_left 99 99 3600 $((2 * 86400))
echo '{"claude":{"7d":true}}' >"$cache/disabled.json"
allow "45 window off" "$edit_call"
deny "45 antigravity stays on" "$gemini_call"
put_times 96 99 - -
deny "45 7d off, 5h stops" "$edit_call" "（5h 96%）"
echo '{"claude":true}' >"$cache/disabled.json"
allow "45 unit off" "$edit_call"
echo '{"antigravity":true}' >"$cache/disabled.json"
allow "45 gemini off" "$gemini_call"
allow "45 claude-gpt off" "$cgpt_call"
deny "45 claude stays on" "$edit_call"
for broken in '{' '[]' '"true"' 'null' '{"claude":false}' '{"claude":1}' '{"claude":"yes"}' '{"claude":{"5h":"yes","7d":1}}'; do
    printf '%s\n' "$broken" >"$cache/disabled.json"
    deny "45 stays on with $broken" "$edit_call"
    check "45 disable over $broken" eq "$("$BASH" "$guard" disable claude 7d)" "off: claude 7d"
    printf '%s\n' "$broken" >"$cache/disabled.json"
    check "45 enable over $broken" eq "$("$BASH" "$guard" enable claude 7d)" "off: none"
done

# 46: status with units off and no cache
new_env
mkdir -p "$cache"
echo '{"claude":{"7d":true},"antigravity":true}' >"$cache/disabled.json"
touch "$cache/disabled"
check "46 status" eq "$(guard_status)" "claude: unknown
  5h: unknown
  7d: unknown · off
antigravity-gemini: unknown
  5h: unknown · off
  7d: unknown · off
antigravity-claude-gpt: unknown
  5h: unknown · off
  7d: unknown · off
off: claude 7d, antigravity
guard: disabled
cache: $cache"

# 47: agent-usage through links, one of them relative
new_env
mkdir -p "$HOME/bin"
ln -s "$repo_root/bin/agent-usage" "$T/bin/agent-usage-target"
ln -s ../../bin/agent-usage-target "$HOME/bin/agent-usage"
usage_cmd() { "$BASH" "$HOME/bin/agent-usage" "$@"; }
disabled_value() { cache_value "$cache/disabled.json" .; }
check "47 status without arguments" eq "$(usage_cmd)" "$(guard_status)"
check "47 status" eq "$(usage_cmd status)" "$(guard_status)"
check "47 disable a window" eq "$(usage_cmd disable claude 7d)" "off: claude 7d"
check "47 window value" eq "$(disabled_value)" '{"claude":{"7d":true}}'
usage_cmd disable claude 5h >/dev/null
check "47 both windows become the unit" eq "$(disabled_value)" '{"claude":true}'
usage_cmd enable claude 5h >/dev/null
check "47 opening a unit" eq "$(disabled_value)" '{"claude":{"7d":true}}'
usage_cmd enable claude 7d >/dev/null
check "47 empty file removed" test ! -e "$cache/disabled.json"
check "47 disable a unit" eq "$(usage_cmd disable antigravity)" "off: antigravity"
check "47 disable all" eq "$(usage_cmd disable all)" "off: claude, antigravity"
check "47 disable all makes no disabled file" test ! -e "$cache/disabled"
check "47 enable one unit after all" eq "$(usage_cmd enable claude)" "off: antigravity"
usage_cmd enable all >/dev/null
check "47 disable all 5h" eq "$(usage_cmd disable all 5h)" "off: claude 5h, antigravity 5h"
usage_cmd disable all 7d >/dev/null
check "47 enable all 5h" eq "$(usage_cmd enable all 5h)" "off: claude 7d, antigravity 7d"
echo '{"claude":{"7d":true,"x":true},"other":true}' >"$cache/disabled.json"
usage_cmd disable antigravity >/dev/null
check "47 unknown keys dropped" eq "$(disabled_value)" '{"claude":{"7d":true},"antigravity":true}'
touch "$cache/disabled"
warning=$(usage_cmd enable all 7d 2>&1 >/dev/null)
check "47 enable all 7d keeps disabled" test -e "$cache/disabled"
check "47 enable all 7d warns" has "$warning" "still off"
warning=$(usage_cmd enable claude 2>&1 >/dev/null)
check "47 enable claude warns" has "$warning" "still off"
check "47 enable all removes both" eq "$(usage_cmd enable all 2>&1)" "off: none"
# shellcheck disable=SC2016 # expanded later by eval
check "47 both files gone" eval '[ ! -e "$cache/disabled" ] && [ ! -e "$cache/disabled.json" ]'
warning=$(USAGE_GUARD=off usage_cmd enable all 2>&1 >/dev/null)
check "47 USAGE_GUARD=off warns" has "$warning" "still off"
for args in 'disable' 'disable codex' 'disable claude 1h' 'enable claude 5h x' 'status x' 'refresh' 'bogus'; do
    # shellcheck disable=SC2086 # split into arguments
    out=$(usage_cmd $args 2>/dev/null)
    check "47 exit 2: $args" eq "$?:$out" "2:"
done
out=$(usage_cmd "" 2>/dev/null)
check "47 empty argument" eq "$?:$out" "2:"
out=$(usage_cmd disable claude "" 2>/dev/null)
check "47 empty window" eq "$?:$out" "2:"
out=$(usage_cmd --help)
check "47 help" eq "$?:$(printf '%s' "$out" | head -n 1)" "0:usage: agent-usage [status]"

# 48: the other Antigravity pool in Claude's reason
new_env
offer="Antigravity のワーカーを Claude のモデル（claude-opus-5-5）で動かす手がある"
offered() { has "$(reason "$1")" "$offer"; }
not_offered() { ! offered "$1"; }
put_times 92 0 - -
check "48 no Antigravity cache" not_offered "$agent_call"
put_agy 0 0 0 50
check "48 room left" has "$(reason "$agent_call")" "${offer}（枠は別、今 5h 0%・7d 50%）。"
put_times 96 0 - -
check "48 Edit at stop" offered "$edit_call"
put_agy 0 0 0 85
check "48 little left" not_offered "$agent_call"
echo '{"antigravity":true}' >"$cache/disabled.json"
check "48 little left while off" not_offered "$agent_call"
rm -f "$cache/disabled.json"
put_agy_left 0 99 3600 3600
check "48 resets soon" offered "$agent_call"
put_agy 91 0 0 0
check "48 not in the Gemini reason" not_offered "$gemini_call"

# 49: the disable arguments in the reason
new_env
put_times 92 86 - -
check "49 two Claude windows" has "$(reason "$agent_call")" "（agent-usage disable claude）。"
put_agy_left 91 86 3600 $((2 * 86400))
check "49 two Antigravity windows" has "$(reason "$gemini_call")" "（agent-usage disable antigravity）。"
put_agy_left 0 86 3600 $((2 * 86400))
check "49 one Antigravity window" has "$(reason "$gemini_call")" "（agent-usage disable antigravity 7d）。"

# ============ setup-ai.sh

orca_hook='{"matcher":"*","hooks":[{"type":"command","command":"/orca/hooks/pre-tool-use.sh"}]}'
source_hooks=$(jq -r '.hooks.PreToolUse | map(tojson) | join(",")' "$repo_root/ai/claude-hooks.json")
setup_ai() {
    local dir="$1"
    shift
    "$BASH" "$dir/scripts/setup-ai.sh" --home "$H" ${1+"$@"} >/dev/null 2>&1
}
settings_hooks() { jq -c '.hooks.PreToolUse' "$H/.claude/settings.json"; }
sorted() { printf '%s' "$1" | jq -c sort; }

# 26
new_env
H=$T/target
mkdir -p "$H/.claude"
jq -n --argjson h "$orca_hook" '{statusLine: {type: "command", command: "/orca/statusline.sh"}, hooks: {PreToolUse: [$h]}}' >"$H/.claude/settings.json"
setup_ai "$repo_root"
check "26 Orca hook kept, ours added" eq "$(settings_hooks)" "[$orca_hook,$source_hooks]"
check "26 statusLine unchanged" eq "$(jq -c .statusLine "$H/.claude/settings.json")" '{"type":"command","command":"/orca/statusline.sh"}'
check "26 state records the hook" eq "$(jq -c '.hooks.PreToolUse | sort' "$H/.claude/.dotfiles-permissions.json")" "$(sorted "[$source_hooks]")"

# 27
before=$(cat "$H/.claude/settings.json" "$H/.claude/.dotfiles-permissions.json")
setup_ai "$repo_root"
check "27 second run changes nothing" eq "$(cat "$H/.claude/settings.json" "$H/.claude/.dotfiles-permissions.json")" "$before"
check "27 --check passes" setup_ai "$repo_root" --check

# 32
# shellcheck disable=SC2016 # expanded later by eval
check "32 usage-guard link" eval '[ -L "$H/.claude/usage-guard" ] && [ "$H/.claude/usage-guard" -ef "$repo_root/ai/usage-guard" ]'

# 31
jq --argjson h "$orca_hook" '.hooks.PreToolUse = [$h]' "$H/.claude/settings.json" >"$T/s.json"
mv "$T/s.json" "$H/.claude/settings.json"
# shellcheck disable=SC2016 # expanded later by eval
check "31 removed hook is drift" eval '! setup_ai "$repo_root" --check'

# 28
new_env
H=$T/target
mkdir -p "$H"
setup_ai "$repo_root"
check "28 settings created with the hook" eq "$(settings_hooks)" "[$source_hooks]"

# 29, 30: change the source in a copy of the repository
new_env
H=$T/target
mkdir -p "$H/.claude" "$T/repo"
cp -R "$repo_root/ai" "$repo_root/scripts" "$T/repo/"
jq -n --argjson h "$orca_hook" '{hooks: {PreToolUse: [$h]}}' >"$H/.claude/settings.json"
setup_ai "$T/repo"
jq '.hooks.PreToolUse[0].hooks[0].command = "bash new-guard.sh"' "$repo_root/ai/claude-hooks.json" >"$T/repo/ai/claude-hooks.json"
new_hooks=$(jq -r '.hooks.PreToolUse | map(tojson) | join(",")' "$T/repo/ai/claude-hooks.json")
setup_ai "$T/repo"
check "29 changed hook replaces the old one" eq "$(sorted "$(settings_hooks)")" "$(sorted "[$orca_hook,$new_hooks]")"
echo '{}' >"$T/repo/ai/claude-hooks.json"
setup_ai "$T/repo"
check "30 removed hook goes, Orca hook stays" eq "$(settings_hooks)" "[$orca_hook]"
check "30 state has no hooks" eq "$(jq -c 'has("hooks")' "$H/.claude/.dotfiles-permissions.json")" false

# 33-38: env
settings_env() { jq -c '.env' "$H/.claude/settings.json"; }
state_env() { jq -c '.env' "$H/.claude/.dotfiles-permissions.json"; }
set_env() {
    jq "$1" "$H/.claude/settings.json" >"$T/s.json"
    mv "$T/s.json" "$H/.claude/settings.json"
}

# 33
new_env
H=$T/target
mkdir -p "$H/.claude"
echo '{"env":{"FOO":"bar"}}' >"$H/.claude/settings.json"
setup_ai "$repo_root"
check "33 env added, user env kept" eq "$(settings_env)" '{"FOO":"bar","DISABLE_AUTOUPDATER":"1"}'
check "33 state records only ours" eq "$(state_env)" '{"DISABLE_AUTOUPDATER":"1"}'
check "33 --check passes" setup_ai "$repo_root" --check

# 34
set_env 'del(.env.DISABLE_AUTOUPDATER)'
# shellcheck disable=SC2016 # expanded later by eval
check "34 removed env is drift" eval '! setup_ai "$repo_root" --check'

# 35
set_env '.env.DISABLE_AUTOUPDATER = "0"'
out=$("$BASH" "$repo_root/scripts/setup-ai.sh" --home "$H" 2>&1)
check "35 user value kept" eq "$(settings_env)" '{"FOO":"bar","DISABLE_AUTOUPDATER":"0"}'
check "35 user value not recorded" eq "$(state_env)" null
check "35 kept message" has "$out" 'setup-ai: kept your env.DISABLE_AUTOUPDATER: 0 (ai/ has 1)'
check "35 --check passes" setup_ai "$repo_root" --check

# 36, 37: change the source in a copy of the repository
new_env
H=$T/target
mkdir -p "$H/.claude" "$T/repo"
cp -R "$repo_root/ai" "$repo_root/scripts" "$T/repo/"
echo '{"env":{"FOO":"bar"}}' >"$H/.claude/settings.json"
setup_ai "$T/repo"
echo '{"env":{"DISABLE_AUTOUPDATER":"2"}}' >"$T/repo/ai/claude-env.json"
setup_ai "$T/repo"
check "36 changed env value follows" eq "$(settings_env)" '{"FOO":"bar","DISABLE_AUTOUPDATER":"2"}'
check "36 state follows" eq "$(state_env)" '{"DISABLE_AUTOUPDATER":"2"}'
echo '{}' >"$T/repo/ai/claude-env.json"
setup_ai "$T/repo"
check "37 removed env goes, user env stays" eq "$(settings_env)" '{"FOO":"bar"}'
check "37 state has no env" eq "$(jq -c 'has("env")' "$H/.claude/.dotfiles-permissions.json")" false

# 38: no user env, and a value the user had set before we did is not ours to remove
new_env
H=$T/target
mkdir -p "$H/.claude" "$T/repo"
cp -R "$repo_root/ai" "$repo_root/scripts" "$T/repo/"
echo '{}' >"$H/.claude/settings.json"
setup_ai "$T/repo"
echo '{}' >"$T/repo/ai/claude-env.json"
setup_ai "$T/repo"
check "38 empty env removed" eq "$(jq -c 'has("env")' "$H/.claude/settings.json")" false
echo '{"env":{"DISABLE_AUTOUPDATER":"1"}}' >"$H/.claude/settings.json"
cp "$repo_root/ai/claude-env.json" "$T/repo/ai/claude-env.json"
setup_ai "$T/repo"
check "38 same value set by hand is not recorded" eq "$(state_env)" null
echo '{}' >"$T/repo/ai/claude-env.json"
setup_ai "$T/repo"
check "38 hand-set value stays" eq "$(settings_env)" '{"DISABLE_AUTOUPDATER":"1"}'

# 39: the force-push ask rules leave where the hook is merged, and stay where it is not
settings_ask() { jq -c '[.permissions.ask[] | select(test("^Bash.*force-with-lease"))] | length' "$H/.claude/settings.json"; }
new_env
H=$T/target
mkdir -p "$H/.claude" "$T/repo"
cp -R "$repo_root/ai" "$repo_root/scripts" "$T/repo/"
jq -s '.[0].permissions.ask += .[1].permissions.ask | .[0]' "$repo_root/ai/claude-permissions.json" \
    "$repo_root/ai/claude-permissions-no-hooks.json" >"$T/repo/ai/claude-permissions.json"
setup_ai "$T/repo"
check "39 old rules distributed" eq "$(settings_ask)" 2
cp "$repo_root/ai/claude-permissions.json" "$T/repo/ai/claude-permissions.json"
setup_ai "$T/repo"
check "39 old rules removed" eq "$(settings_ask)" 0
check "39 PowerShell rules stay" eq "$(jq -c '[.permissions.ask[] | select(test("^PowerShell.*force-with-lease"))] | length' "$H/.claude/settings.json")" 2

# 40
new_env
H=$T/target
mkdir -p "$H"
printf '#!/bin/sh\necho MINGW64_NT-10.0\n' >"$T/bin/uname"
chmod +x "$T/bin/uname"
setup_ai "$repo_root"
check "40 Windows keeps the rules" eq "$(settings_ask)" 2
check "40 Windows has no hooks" eq "$(jq -c 'has("hooks")' "$H/.claude/settings.json")" false
check "40 --check passes" setup_ai "$repo_root" --check

# ============ summary

if [ -n "$failures" ]; then
    printf 'test-usage-guard: %s passed, failed:\n%s' "$passed" "$failures" >&2
    exit 1
fi
echo "test-usage-guard: $passed passed"
