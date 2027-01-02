---
name: claude-hook-probe
description: Claude Code のフックに実際に渡される JSON を、使い捨てのプロジェクトで実測する。フックの入力の項目名、ツールごとの `tool_input` / `tool_response` の中身、発火する条件を確かめたいときに使う。フックを作る前や、フックから作るデータの期待値を決めるときに使う。
---

# フックに渡る JSON を実測する

フックの入力は文書と実物がずれる。項目名を記憶で書くと、フックは静かに何もしないまま通る。使い捨てのプロジェクトで 1 回記録すれば確定する。

## 1. 記録するだけのフックを置く

```bash
P=$(mktemp -d /tmp/hookprobe.XXXXXX)
mkdir -p "$P/.claude"
cat > "$P/.claude/settings.json" <<'EOF'
{
  "hooks": {
    "PostToolUse": [
      { "matcher": "Write|Edit",
        "hooks": [ { "type": "command", "command": "cat >> \"$CLAUDE_PROJECT_DIR/hook-input.jsonl\"" } ] }
    ]
  }
}
EOF
```

- フックは標準入力で JSON を受け取るので、`cat >>` だけで全文が残る。`jq` で絞ると、知りたかった項目を落とす
- `$CLAUDE_PROJECT_DIR` を使う。フックの作業ディレクトリは保証されない
- `matcher` はイベントによって意味が違う。`PostToolUse` はツール名の正規表現
- 題材のファイルを置き、`git init` してコミットしておく（差分で結果を確かめるため）

## 2. `claude -p` に実際に動かさせる

```bash
cd "$P"
echo '<やらせること>' | claude -p --permission-mode acceptEdits --allowedTools "Edit,Read"
```

- **プロンプトは標準入力で渡す。** `--allowedTools "..." "<プロンプト>"` と後ろに置くと、プロンプトがツール名として読まれて起動しない
- **`--permission-mode acceptEdits` を付ける。** Plan Mode が既定の環境では、計画を出すだけでツールを呼ばず、フックが一度も発火しない（`hook-input.jsonl` ができないときは、まずこれを疑う）
- 指示は 1 ツール 1 回で済む形に絞る（「`beta` を `BETA` に変える。ほかは何もしない」）。余計な操作が混ざると、どの行がどの操作か分からなくなる

## 3. 記録を読む

```bash
python3 -I -c '
import json,sys
for line in open(sys.argv[1]):
    d=json.loads(line)
    print(d["tool_name"], sorted(d.keys()))
    print("  input :", sorted((d.get("tool_input") or {}).keys()))
    print("  output:", sorted((d.get("tool_response") or {}).keys()))
' hook-input.jsonl
```

実測した形（`PostToolUse` / `Edit`）:

| 場所 | 項目 |
|---|---|
| 最上位 | `hook_event_name` `tool_name` `tool_input` `tool_response` `tool_use_id` `cwd` `session_id` `transcript_path` `prompt_id` `model` `effort` `permission_mode` `context_window` `duration_ms` |
| `tool_input` | `file_path` `old_string` `new_string` `replace_all` |
| `tool_response` | `filePath` `oldString` `newString` `replaceAll` `originalFile` `structuredPatch` `userModified` |

- **`tool_input` はスネークケース、`tool_response` はキャメルケース**で、同じ値が別の名前で入っている。片方の名前でもう片方を読むと `None` になる
- **`tool_response.originalFile` は編集前の全文。** 編集後の姿は次の編集の `originalFile` か、最後のファイルそのもの。期待値は計算で作らず、ここから取る
- ツールや版で変わるので、作るフックが読む項目は、その版で 1 回記録して確かめる

## 4. 片付ける

```bash
cd / && rm -rf "$P"
```

使い捨てのプロジェクトは必ず消す。`.claude/settings.json` が残っていると、そのディレクトリで動かしたセッションに効き続ける。
