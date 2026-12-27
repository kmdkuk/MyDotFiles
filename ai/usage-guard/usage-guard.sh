#!/usr/bin/env bash
# Keep a margin on the Claude and Antigravity usage limits.
# Runs on Linux and macOS (bash 3.2, BSD tools).
#
# usage: usage-guard.sh refresh [claude|antigravity|all]
#            read usage from the CLIs into the cache
#        usage-guard.sh status
#            print the stage of each unit (refreshes an old cache first)
#        usage-guard.sh pre-tool-use
#            Claude Code PreToolUse hook: deny new work, edits and commits near the limits
#        usage-guard.sh disable|enable <claude|antigravity|all> [5h|7d]
#            switch the guard per unit and window (<cache dir>/disabled.json)
#
# The whole guard is off when USAGE_GUARD=off or when <cache dir>/disabled exists.
# A window that resets soon (5h: 30 minutes, 7d: 24 hours) does not stop anything.
# No "set -e": a hook that exits 2 blocks the tool call.

script_path=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")
cache_dir=${XDG_CACHE_HOME:-$HOME/.cache}/agent-usage
now=${USAGE_GUARD_NOW:-$(date +%s)}

# Seconds before a cache is refreshed, before it no longer counts, and before a lock is stale.
refresh_after=300
valid_for=900
lock_stale_after=120

# Hooks run in a shell that has not read .bashrc, so find jq the way setup-ai.sh does.
setup_jq() {
    if [ -z "${AQUA_GLOBAL_CONFIG:-}" ]; then
        export AQUA_GLOBAL_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/aquaproj-aqua/aqua.yaml"
    fi
    if ! jq --version >/dev/null 2>&1; then
        export PATH="$PATH:${AQUA_ROOT_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/aquaproj-aqua}/bin"
    fi
    jq --version >/dev/null 2>&1
}

# For the hook: no "jq --version" run. When jq still does not work, the later jq
# calls fail and the hook lets the call through.
setup_jq_quick() {
    if [ -z "${AQUA_GLOBAL_CONFIG:-}" ]; then
        export AQUA_GLOBAL_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/aquaproj-aqua/aqua.yaml"
    fi
    if ! command -v jq >/dev/null 2>&1; then
        export PATH="$PATH:${AQUA_ROOT_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/aquaproj-aqua}/bin"
    fi
}

guard_disabled() {
    [ "${USAGE_GUARD:-}" = off ] || [ -e "$cache_dir/disabled" ]
}

claude_config_dir() {
    local dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
    while [ "${dir%/}" != "$dir" ] && [ "$dir" != / ]; do
        dir=${dir%/}
    done
    printf '%s' "$dir"
}

# One cache per Claude account.
claude_key() {
    claude_config_dir | cksum | awk '{print $1}'
}

# Per target paths: cache_file, lock_dir, attempt_file, cli.
target_paths() {
    case "$1" in
        claude)
            local key
            key=$(claude_key)
            cache_file=$cache_dir/claude-$key.json
            lock_dir=$cache_dir/.refresh-claude-$key.lock
            attempt_file=$cache_dir/.refresh-claude-$key.attempt
            cli=claude
            ;;
        antigravity)
            cache_file=$cache_dir/antigravity.json
            lock_dir=$cache_dir/.refresh-antigravity.lock
            attempt_file=$cache_dir/.refresh-antigravity.attempt
            cli=agy
            ;;
        *) return 1 ;;
    esac
}

# True when the timestamp in file $1 is missing, not a number, or more than $2 seconds old.
older_than() {
    local ts
    ts=$(cat "$1" 2>/dev/null)
    case "$ts" in
        '' | *[!0-9]*) return 0 ;;
    esac
    [ $((now - ts)) -gt "$2" ]
}

# Print the cache as compact JSON, or null when it is missing or broken.
read_cache() {
    local json
    json=$(jq -cs '.[0] | if type == "object" then . else null end' "$1" 2>/dev/null)
    [ -n "$json" ] || json=null
    printf '%s' "$json"
}

# True when the cache is missing, broken, or older than $refresh_after.
cache_old() {
    jq -e --argjson now "$now" --argjson after "$refresh_after" \
        '(.updated_at | type) == "number" and ($now - .updated_at) <= $after' "$1" >/dev/null 2>&1 && return 1
    return 0
}

write_file() {
    local file="$1" content="$2" tmp
    mkdir -p "$cache_dir" || return 1
    tmp=$(mktemp "$cache_dir/.tmp.XXXXXX") || return 1
    if printf '%s\n' "$content" >"$tmp" && mv -f "$tmp" "$file"; then
        return 0
    fi
    rm -f "$tmp"
    return 1
}

# --- running the CLIs

# macOS has no timeout(1). The command writes to the caller's stdout (a file), so
# nothing waits on the watcher's output.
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
        kill -TERM "$pid" 2>/dev/null
        sleep 1
        if kill -0 "$pid" 2>/dev/null; then
            kill -KILL "$pid" 2>/dev/null
        fi
    ) </dev/null >/dev/null 2>&1 &
    watcher=$!
    wait "$pid"
    status=$?
    kill -TERM "$watcher" 2>/dev/null
    wait "$watcher" 2>/dev/null
    return "$status"
}

# Run a CLI without the parent session's variables, so it neither joins that session
# nor reports events of a session Orca does not know. CLAUDE_CONFIG_DIR stays: it picks the account.
run_cli() {
    (
        cd "$cache_dir" || exit 1
        for name in $(env | awk -F= '/^(ORCA_|CLAUDECODE=|CLAUDE_CODE_|CLAUDE_PID=|CLAUDE_EFFORT=|CLAUDE_AGENT_SDK_)/ {print $1}'); do
            unset "$name" 2>/dev/null
        done
        run_with_timeout "${USAGE_GUARD_TIMEOUT:-30}" "$@"
    )
}

# --- locks

held_locks=""
release_locks() {
    local lock
    while IFS= read -r lock; do
        [ -n "$lock" ] && rm -rf "$lock"
    done <<EOF
$held_locks
EOF
    held_locks=""
}

take_lock() {
    local lock="$1"
    if ! mkdir "$lock" 2>/dev/null; then
        # The holder may not have written ts yet; give it a moment before calling it stale.
        if [ ! -s "$lock/ts" ]; then
            sleep 1
        fi
        older_than "$lock/ts" "$lock_stale_after" || return 1
        rm -rf "$lock"
        mkdir "$lock" 2>/dev/null || return 1
    fi
    held_locks="$held_locks$lock
"
    printf '%s\n' "$now" >"$lock/ts"
}

# --- refresh

# shellcheck disable=SC2016 # jq program; $names are jq variables
parse_claude='
def window($lines; $re):
  ([$lines[] | select(test($re)) | capture($re)] | .[0]) as $m
  | if $m == null then null
    else {used_percentage: ($m.pct | tonumber),
          resets: ([$m.rest | select(test("· resets (?<r>.+)$")) | capture("· resets (?<r>.+)$").r
                    | sub("^\\s+"; "") | sub("\\s+$"; "")] | .[0]),
          rest: $m.rest}
    end;
# "3h 38m of 5h" is the time already gone, so the reset is what is left of 5 hours.
def with_resets_at:
  "· (?:(?<h>[0-9]+)h(?: (?<m>[0-9]+)m)?|(?<only_m>[0-9]+)m) of 5h(?=$| |·)" as $re
  | ([.rest | select(test($re)) | capture($re)
      | ((.h // "0") | tonumber) * 3600 + ((.m // .only_m // "0") | tonumber) * 60] | .[0]) as $gone
  | if $gone == null or $gone > 18000 then . else . + {resets_at: ($now + 18000 - $gone)} end
  | del(.rest);
def with_day:
  "· day (?<d>[0-9]+) of 7(?=$| |·)" as $re
  | ([.rest | select(test($re)) | capture($re).d | tonumber] | .[0]) as $day
  | if $day == null or $day < 1 or $day > 7 then . else . + {day: $day} end
  | del(.rest);
if type != "object" or .is_error == true or (.result | type) != "string" then empty
else
  [.result | split("\n")[] | gsub("\r"; "") | sub("^\\s+"; "") | sub("\\s+$"; "")] as $lines
  | {five_hour: (window($lines; "^Current session: (?<pct>[0-9.]+)% used(?<rest>.*)$")
                 | if . == null then . else with_resets_at end),
     seven_day: (window($lines; "^Current week \\(all models\\): (?<pct>[0-9.]+)% used(?<rest>.*)$")
                 | if . == null then . else with_day end)}
  | with_entries(select(.value != null))
  | if . == {} then empty else {config_dir: $cfg, updated_at: $now} + . end
end'

# shellcheck disable=SC2016 # jq program; $names are jq variables
parse_antigravity='
def bucket($b; $id):
  ([$b[] | select(.id == $id)] | .[0]) as $x
  | if $x == null then null
    else {used_percentage: ((1 - $x.remaining_fraction) * 100),
          resets_at: (try ($x.reset_time | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601) catch null)}
    end;
def group($b; $five; $seven):
  {five_hour: bucket($b; $five), seven_day: bucket($b; $seven)} | with_entries(select(.value != null));
if type != "object" or .status != "SUCCESS" then empty
else
  [.command.data.groups[]?.buckets[]? | select(type == "object" and (.remaining_fraction | type) == "number")] as $b
  | {gemini: group($b; "gemini-5h"; "gemini-weekly"), claude_gpt: group($b; "3p-5h"; "3p-weekly")}
  | with_entries(select(.value != {}))
  | if . == {} then empty else {updated_at: $now} + . end
end'

# Refresh one target. A failure leaves the cache as it is; its age then marks it unknown.
refresh_target() {
    local target="$1" out json
    target_paths "$target" || return 0
    command -v "$cli" >/dev/null 2>&1 || return 0
    mkdir -p "$cache_dir" || return 0
    take_lock "$lock_dir" || return 0
    printf '%s\n' "$now" >"$attempt_file"

    out=$(mktemp "$cache_dir/.tmp.XXXXXX") || {
        release_locks
        return 0
    }
    case "$target" in
        claude)
            run_cli claude -p /usage --no-session-persistence --settings '{"disableAllHooks":true}' --output-format json >"$out" 2>/dev/null
            json=$(jq -c --arg cfg "$(claude_config_dir)" --argjson now "$now" "$parse_claude" "$out" 2>/dev/null)
            ;;
        antigravity)
            run_cli agy usage --json >"$out" 2>/dev/null
            json=$(jq -c --argjson now "$now" "$parse_antigravity" "$out" 2>/dev/null)
            ;;
    esac
    rm -f "$out"
    if [ -n "$json" ]; then
        write_file "$cache_file" "$json"
    fi
    release_locks
}

cmd_refresh() {
    local target="${1:-all}"
    case "$target" in
        claude | antigravity | all) ;;
        *)
            echo "usage: usage-guard.sh refresh [claude|antigravity|all]" >&2
            exit 2
            ;;
    esac
    setup_jq || exit 0
    trap release_locks EXIT
    trap 'exit 1' INT TERM HUP
    if [ "$target" = all ]; then
        refresh_target claude
        refresh_target antigravity
    else
        refresh_target "$target"
    fi
}

# --- disabled.json (shared by status, pre-tool-use, disable and enable)

# Takes the file as text in $disabled_text. Anything unreadable leaves the guard on.
# shellcheck disable=SC2016 # jq program; $names are jq variables
off_lib='
def off_config: (try fromjson catch null) | if type == "object" then . else {} end;
($disabled_text | off_config) as $off_cfg
| def is_off($unit; $kind):
  $off_cfg[$unit] as $u | $u == true or (($u | type) == "object" and $u[$kind] == true);
def off_list:
  [("claude", "antigravity") as $n
   | if $off_cfg[$n] == true then $n
     else ("5h", "7d") as $k | select(is_off($n; $k)) | "\($n) \($k)"
     end]
  | join(", ");
'

disabled_json_text() {
    if [ -f "$cache_dir/disabled.json" ]; then
        cat "$cache_dir/disabled.json" 2>/dev/null
    fi
}

# --- stages (shared by status and pre-tool-use)

# raw_level is the stage by the percentage alone; level is what stops work.
# shellcheck disable=SC2016 # jq program; $names are jq variables
stage_lib='
def level_name: ["ok", "low", "no-new-work", "stop"][.];
def window_level($kind; $p):
  (if $kind == "5h" then [75, 90, 95] else [70, 85, 95] end) | map(select($p >= .)) | length;
def valid($c): ($c | type) == "object" and ($c.updated_at | type) == "number" and ($now - $c.updated_at) <= $valid_for;
# Seconds until the reset, or null when unknown. Day N of 7 counts as N days gone.
def remaining($w):
  if ($w.resets_at | type) == "number" then $w.resets_at - $now
  elif ($w.day | type) == "number" and $w.day >= 1 and $w.day <= 7 then (7 - $w.day) * 86400
  else null end;
def round1: (. * 10 | round) / 10;
# For 7d: days until the limit at the average rate so far, when that is before the reset.
def pace($p; $left):
  if $p < 10 or $left == null then null
  else (7 - $left / 86400) as $gone
  | if $gone <= 0 then null
    else {runs_out: ((if $p >= 100 then 0 else (100 - $p) * $gone / $p end) | round1),
          resets: ($left / 86400 | round1)}
    | if .runs_out < .resets then . else null end
    end
  end;
def window($c; $w; $kind; $name):
  if (valid($c) | not) or ($w | type) != "object" or ($w.used_percentage | type) != "number" then null
  elif ($w.resets_at | type) == "number" and $w.resets_at <= $now then null
  else remaining($w) as $left
  | window_level($kind; $w.used_percentage) as $raw
  | ($left != null and $left < (if $kind == "5h" then 1800 else 86400 end)) as $use_up
  | is_off($name; $kind) as $off
  | {kind: $kind, pct: $w.used_percentage, raw_level: $raw, use_up: $use_up, off: $off,
     level: (if $use_up or $off then 0 else $raw end),
     pace: (if $kind == "7d" and ($use_up or $off | not) then pace($w.used_percentage; $left) else null end),
     reset: (if ($w.resets | type) == "string" then $w.resets
             elif ($w.resets_at | type) == "number" then ($w.resets_at | strflocaltime("%m/%d %H:%M"))
             else null end)}
  end;
def field($o; $k): if ($o | type) == "object" then $o[$k] else null end;
def unit($c; $g; $name):
  [window($c; field($g; "five_hour"); "5h"; $name), window($c; field($g; "seven_day"); "7d"; $name)] as $ws
  | {windows: $ws, level: ([$ws[] | select(. != null) | .level] | max)};
def pct: . + 0.5 | floor;
'

# Load both caches as compact JSON (null when missing or broken) into claude_json and agy_json.
load_caches() {
    target_paths claude
    claude_json=$(read_cache "$cache_file")
    target_paths antigravity
    agy_json=$(read_cache "$cache_file")
}

# --- status

cmd_status() {
    local target has_agy=false disabled=false
    if ! setup_jq; then
        echo "usage-guard: jq not found" >&2
        return 0
    fi
    trap release_locks EXIT
    trap 'exit 1' INT TERM HUP
    for target in claude antigravity; do
        target_paths "$target"
        if cache_old "$cache_file"; then
            refresh_target "$target"
        fi
    done
    load_caches
    command -v agy >/dev/null 2>&1 && has_agy=true
    guard_disabled && disabled=true
    jq -nr --argjson now "$now" --argjson valid_for "$valid_for" \
        --argjson claude "$claude_json" --argjson agy "$agy_json" \
        --argjson has_agy "$has_agy" --argjson disabled "$disabled" --arg dir "$cache_dir" \
        --arg disabled_text "$(disabled_json_text)" \
        "$off_lib$stage_lib"'
def show($label; $name; $u; $c):
  "\($label): \(if $u.level == null then "unknown" else ($u.level | level_name) end)",
  (["5h", "7d"] | to_entries[] | . as $e | $u.windows[$e.key] as $w
   | if $w == null then "  \($e.value): unknown" + (if is_off($name; $e.value) then " · off" else "" end)
     else "  \($e.value): \($w.pct | pct)%"
          + (if $w.reset != null then " · resets \($w.reset)" else "" end)
          + " · updated \((($now - $c.updated_at) / 60) | floor)m ago"
          + (if $w.use_up then " · resets soon, use it up" else "" end)
          + (if $w.off then " · off" else "" end)
          + (if $w.pace != null then " · pace: runs out in ~\($w.pace.runs_out)d, resets in ~\($w.pace.resets)d" else "" end)
     end);
{windows: [null, null], level: null} as $none
| show("claude"; "claude"; unit($claude; $claude; "claude"); $claude),
  show("antigravity-gemini"; "antigravity";
       if $has_agy then unit($agy; field($agy; "gemini"); "antigravity") else $none end; $agy),
  show("antigravity-claude-gpt"; "antigravity";
       if $has_agy then unit($agy; field($agy; "claude_gpt"); "antigravity") else $none end; $agy),
  (off_list | if . == "" then empty else "off: \(.)" end),
  (if $disabled then "guard: disabled" else empty end),
  "cache: \($dir)"'
}

# --- disable and enable

# shellcheck disable=SC2016 # jq program; $names are jq variables
toggle_jq='
# Drop what the guard does not read, so that an edit cannot keep or revive it.
def clean:
  . as $in
  | reduce ("claude", "antigravity") as $u ({};
      $in[$u] as $v
      | if $v == true then .[$u] = true
        elif ($v | type) == "object" then
          ([("5h", "7d") as $k | select($v[$k] == true) | {($k): true}] | add) as $o
          | if $o == null then . else .[$u] = (if ($o | length) == 2 then true else $o end) end
        else . end);
reduce (if $target == "all" then ("claude", "antigravity") else $target end) as $u ($off_cfg | clean;
  if $op == "disable" then
    if $kind == "" then .[$u] = true
    elif .[$u] == true then .
    else .[$u][$kind] = true | if .[$u]["5h"] and .[$u]["7d"] then .[$u] = true else . end
    end
  elif $kind == "" then del(.[$u])
  elif has($u) | not then .
  else (if .[$u] == true then {"5h": true, "7d": true} else .[$u] end | del(.[$kind])) as $rest
    | if $rest == {} then del(.[$u]) else .[$u] = $rest end
  end)'

toggle_usage() {
    echo "usage: usage-guard.sh disable|enable <claude|antigravity|all> [5h|7d]" >&2
    exit 2
}

cmd_toggle() {
    local op="$1" target="${2:-}" kind="${3:-}" file=$cache_dir/disabled.json json list
    [ $# -ge 2 ] && [ $# -le 3 ] || toggle_usage
    case "$target" in
        claude | antigravity | all) ;;
        *) toggle_usage ;;
    esac
    if [ $# -eq 3 ]; then
        case "$kind" in
            5h | 7d) ;;
            *) toggle_usage ;;
        esac
    fi
    if ! setup_jq; then
        echo "usage-guard: jq not found" >&2
        return 1
    fi
    json=$(jq -nc --arg disabled_text "$(disabled_json_text)" --arg op "$op" --arg target "$target" --arg kind "$kind" \
        "$off_lib$toggle_jq") || return 1
    if [ "$json" = '{}' ]; then
        rm -f "$file" || return 1
    else
        write_file "$file" "$json" || return 1
    fi
    if [ "$op" = enable ]; then
        if [ "$target" = all ] && [ -z "$kind" ]; then
            rm -f "$cache_dir/disabled" || return 1
        fi
        if guard_disabled; then
            echo "usage-guard: the whole guard is still off ($cache_dir/disabled or USAGE_GUARD=off)" >&2
        fi
    fi
    list=$(jq -nr --arg disabled_text "$json" "$off_lib"'off_list') || return 1
    echo "off: ${list:-none}"
}

# --- pre-tool-use

# Split a shell command into simple commands and words (quotes followed, not expanded),
# and print what each simple command starts: new-claude, new-gemini, new-cgpt or commit.
# $(...), backquotes and "bash -c" are not looked into.
# shellcheck disable=SC2016 # awk program; quotes and $ are meant for awk, not the shell
classify_awk='
function analyze(   i, b, j, x, a, m) {
  i = 1
  while (i <= nw && words[i] ~ /^[A-Za-z_][A-Za-z0-9_]*=/) i++
  if (i > nw) { nw = 0; return }
  b = words[i]
  sub(/.*\//, "", b)
  if (b == "orca" || b == "orca.exe") {
    if (i + 2 <= nw && ((words[i+1] == "worktree" && words[i+2] == "create") ||
                        (words[i+1] == "orchestration" && words[i+2] == "worker-start"))) {
      a = ""; m = ""
      for (j = i + 3; j <= nw; j++) {
        x = words[j]
        if (x == "--agent" && j < nw) { j++; a = words[j] }
        else if (substr(x, 1, 8) == "--agent=") a = substr(x, 9)
        else if (x == "--model" && j < nw) { j++; m = words[j] }
        else if (substr(x, 1, 8) == "--model=") m = substr(x, 9)
      }
      a = tolower(a); m = tolower(m)
      if (a == "" || a == "claude") print "new-claude"
      else if (a == "antigravity") {
        if (m == "" || m ~ /^gemini/) print "new-gemini"
        else print "new-cgpt"
      }
    }
  } else if (b == "git") {
    for (j = i + 1; j <= nw; j++) {
      x = words[j]
      if (x == "-C" || x == "-c" || x == "--git-dir" || x == "--work-tree" || x == "--namespace") { j++; continue }
      if (substr(x, 1, 1) == "-") continue
      if (x == "commit") print "commit"
      break
    }
  }
  nw = 0
}
function flush() { if (inw) { nw++; words[nw] = w; w = ""; inw = 0 } }
function split_here() { flush(); analyze() }
BEGIN { q = ""; w = ""; inw = 0; nw = 0 }
{
  s = $0; n = length(s); i = 1; cont = 0
  while (i <= n) {
    c = substr(s, i, 1)
    if (q == "\047") {
      if (c == "\047") q = ""; else w = w c
      i++; continue
    }
    if (q == "\"") {
      if (c == "\\" && i < n && (substr(s, i + 1, 1) == "\"" || substr(s, i + 1, 1) == "\\")) { w = w substr(s, i + 1, 1); i += 2; continue }
      if (c == "\"") q = ""; else w = w c
      i++; continue
    }
    # A "#" that starts a word starts a comment; the newline still ends the command.
    if (c == "#" && !inw) break
    if (c == "\047" || c == "\"") { q = c; inw = 1; i++; continue }
    if (c == "\\") {
      if (i < n) { w = w substr(s, i + 1, 1); inw = 1; i += 2 } else { cont = 1; i++ }
      continue
    }
    if (c == " " || c == "\t") { flush(); i++; continue }
    # "&" in a redirection such as 2>&1 or &> does not end a command.
    if (c == "&" && ((i > 1 && (substr(s, i - 1, 1) == ">" || substr(s, i - 1, 1) == "<")) || substr(s, i + 1, 1) == ">")) {
      w = w c; inw = 1; i++; continue
    }
    if (c == ";" || c == "|" || c == "&" || c == "(" || c == ")") { split_here(); i++; continue }
    w = w c; inw = 1; i++
  }
  # A newline inside quotes becomes a space; outside, it ends the command.
  if (q != "") w = w " "
  else if (!cont) split_here()
}
END { split_here() }
'

# shellcheck disable=SC2016 # jq program; $names are jq variables
decide_jq='
def wins($u; $min): [$u.windows[] | select(. != null and .level >= $min)];
def wtext($ws): $ws | map("\(.kind) \(.pct | pct)%") | join("・");
def rtext($ws): [$ws[] | select(.reset != null) | "\(.kind): \(.reset)"]
  | if length == 0 then "不明" else join("、") end;
def pace_text($u):
  $u.windows[1].pace as $p
  | if $p == null then ""
    else "7d はこのペースだと約 \($p.runs_out) 日で尽きる見込み（リセットまで約 \($p.resets) 日）。" end;
def use_up_text($u):
  [$u.windows[] | select(. != null and .use_up and .raw_level >= 2)]
  | map("\(.kind) はもうすぐリセットなので使い切ってよい。") | join("");
def other_pool_text($pu):
  [$pu.windows[] | select(. != null)] as $ws
  | if ($ws | length) > 0 and ($ws | all(.use_up or .raw_level < 2))
    then "Antigravity のワーカーを Claude のモデル（claude-opus-5-5）で動かす手がある（枠は別、今 \(wtext($ws))）。"
    else "" end;
def off_text($unit; $ws):
  "止めるのをやめるかはユーザーが決める（agent-usage disable \($unit)\(if ($ws | length) == 1 then " \($ws[0].kind)" else "" end)）。";
def claude_reason($u; $pu):
  if $u.level >= 3 then
    wins($u; 3) as $ws
    | "Claude の利用枠がほぼ尽きた（\(wtext($ws))）。編集・コミット・新しい作業は止める。handoff スキルで引き継ぎメモ（.handoff/）を書き、push 済みかどうかとリセット（\(rtext($ws))）をユーザーに伝えて区切る。再開はリセットの後。"
      + pace_text($u) + use_up_text($u) + other_pool_text($pu) + off_text("claude"; $ws)
  else
    wins($u; 2) as $ws
    | "Claude の利用枠の残りが少ない（\(wtext($ws))）。新しい作業（worktree、Claude のワーカー、サブエージェント）は始めない。今の作業を区切りまで進め、枠のリセット（\(rtext($ws))）をユーザーに伝える。"
      + pace_text($u) + use_up_text($u) + other_pool_text($pu) + off_text("claude"; $ws)
  end;
def agy_reason($name; $u):
  wins($u; 2) as $ws
  | "\($name) の利用枠の残りが少ない（\(wtext($ws))）。Antigravity のワーカーは起動しない。リセット（\(rtext($ws))）を待つか、ほかの手段にするかをユーザーに聞く。"
    + pace_text($u) + use_up_text($u) + off_text("antigravity"; $ws);
unit($claude; $claude; "claude") as $cu
| unit($agy; field($agy; "gemini"); "antigravity") as $gu
| unit($agy; field($agy; "claude_gpt"); "antigravity") as $pu
| ([$actions[] as $a
    | if ($a == "new-claude" and $cu.level >= 2) or (($a == "edit" or $a == "commit") and $cu.level >= 3)
      then claude_reason($cu; $pu) else empty end]
   + [$actions[] as $a
    | if $a == "new-gemini" and $gu.level >= 2 then agy_reason("Antigravity（Gemini）"; $gu)
      elif $a == "new-cgpt" and $pu.level >= 2 then agy_reason("Antigravity（Claude/GPT）"; $pu)
      else empty end])
| if length == 0 then empty
  else {hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: .[0]}}
  end'

# Start a background refresh when no attempt was made lately, no other refresh holds
# the lock, and the CLI is there. Shell only, as this runs on every tool call: every
# refresh writes the attempt file and the cache changes only then, so a recent attempt
# means the cache is as new as it can be.
maybe_refresh_in_background() {
    target_paths "$1" || return 0
    older_than "$attempt_file" "$refresh_after" || return 0
    if [ -d "$lock_dir" ]; then
        older_than "$lock_dir/ts" "$lock_stale_after" || return 0
    fi
    command -v "$cli" >/dev/null 2>&1 || return 0
    mkdir -p "$cache_dir" || return 0
    # The redirection is on the outer subshell: "a && b &" forks a shell for the whole list,
    # and that shell must not hold the hook's stdout either.
    (cd "$cache_dir" && nohup bash "$script_path" refresh "$1" &) </dev/null >/dev/null 2>&1
}

pre_tool_use() {
    local input fields tool="" path="" command="" actions=""
    input=$(cat)
    guard_disabled && return 0
    setup_jq_quick

    maybe_refresh_in_background claude
    maybe_refresh_in_background antigravity

    # One jq call for all fields: each call costs tens of milliseconds through an aqua proxy.
    fields=$(printf '%s' "$input" | jq -r '@sh "tool=\(.tool_name // "") path=\(.tool_input.file_path // .tool_input.notebook_path // "") command=\(.tool_input.command // "")"') || return 0
    eval "$fields" || return 0
    case "$tool" in
        Agent) actions=new-claude ;;
        Edit | Write | MultiEdit | NotebookEdit)
            # Handoff notes are what we ask for when stopping.
            if printf '%s' "$path" | grep -Eq '(^|/)\.handoff/'; then
                return 0
            fi
            actions=edit
            ;;
        Bash)
            actions=$(printf '%s\n' "$command" | LC_ALL=C awk "$classify_awk")
            ;;
        *) return 0 ;;
    esac
    [ -n "$actions" ] || return 0

    # One jq call for the decision: the caches go in as text and are parsed inside.
    local claude_text agy_text disabled_text=""
    target_paths claude
    claude_text=$(cat "$cache_file" 2>/dev/null)
    target_paths antigravity
    agy_text=$(cat "$cache_file" 2>/dev/null)
    # Checked here so that the usual case, without the file, forks nothing more.
    if [ -f "$cache_dir/disabled.json" ]; then
        disabled_text=$(disabled_json_text)
    fi
    jq -nc --argjson now "$now" --argjson valid_for "$valid_for" --arg disabled_text "$disabled_text" \
        --arg claude_text "$claude_text" --arg agy_text "$agy_text" --arg actions_text "$actions" '
        def cache: (try fromjson catch null) | if type == "object" then . else null end;
        ($claude_text | cache) as $claude
        | ($agy_text | cache) as $agy
        | ($actions_text | split("\n") | map(select(. != ""))) as $actions
        | '"$off_lib$stage_lib$decide_jq"
}

case "${1:-}" in
    refresh)
        shift
        cmd_refresh "$@"
        exit 0
        ;;
    status)
        cmd_status
        exit 0
        ;;
    pre-tool-use)
        pre_tool_use 2>/dev/null
        exit 0
        ;;
    disable | enable)
        cmd_toggle "$@"
        ;;
    *)
        echo "usage: usage-guard.sh refresh [claude|antigravity|all] | status | pre-tool-use | disable|enable <claude|antigravity|all> [5h|7d]" >&2
        exit 2
        ;;
esac
