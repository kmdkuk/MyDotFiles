# ai/

Claude Code と Antigravity（と Codex）に共通で配る設定の正本。配布先はこのディレクトリへのリンクなので、直すのは必ずこちら。
このディレクトリは、どのツールも自動では読み込まない。

## 配布

`scripts/setup-ai.sh` が `links.txt` に従ってリンクを作り、Claude Code の権限（`claude-permissions.json`）、環境変数（`claude-env.json`）、hook（`claude-hooks.json`）を `~/.claude/settings.json` にマージする。

```bash
./scripts/setup-ai.sh          # 反映
./scripts/setup-ai.sh --check  # ずれの確認だけ
```

- `setup.sh` / `setup.ps1` から呼ばれる。シェル起動時にも、配布済みの `ai/` が HEAD と違えば実行される（pull したかどうかに関わらず。自分でマージして master を進めたときも拾う）
  - 配布済みのリビジョンは `~/.cache/dotfiles_ai_rev`（`git rev-parse HEAD:ai`）。一致していれば何もしない。実装は `shell/functions/dotfiles.sh` の `ensure_distributed`（`distribute_if_changed` が `ai/` の分を見る）
  - コミットしていない `ai/` の編集は配られない（HEAD で判定するため）。試すなら自分で `./scripts/setup-ai.sh` を実行する
  - すでに起動しているエージェントのセッションには届かない。設定を読み直させるには、そのセッションを開き直す
- Windows では Git Bash で動く。リンクの新規作成には管理者権限（または開発者モード）が要る。作れないときは管理者で `setup.ps1` を実行する
- 同じ場所にある実ファイルは `.bak-<日時>` に退避する（スキルは `skills.bak-<日時>/` へ）。リンクを作れないときも権限と環境変数は反映し、終了コード 1 で終わる
- 権限・環境変数・hook は、自分で足した設定（Orca の hook も）は残す。ここから消したものは配布先からも消える（記録は `~/.claude/.dotfiles-permissions.json`）。Windows では hook をマージしない
- hook に置き換えた権限ルールは `claude-permissions-no-hooks.json` に置く。hook をマージしない Windows にだけ配る
- 環境変数は、配布先で別の値にしたものはその値を残す（`setup-ai: kept your env...` と表示する）
- Claude Code の組み込みの自動更新は `DISABLE_AUTOUPDATER=1` で止めている。Claude Code は aqua（WSL など）と scoop（Windows）で入れ、版は Renovate で上げるため。止めないと、`~/.claude.json` の `installMethod` が `native` のまま残った環境で、ネイティブ版が `~/.local/bin` と `~/.local/share/claude/versions` に入り直し、PATH 上で aqua 版・scoop 版を隠すことがある
- Claude Code は Plan Mode で始まる（`permissions.defaultMode`）。計画を承認すると実行に移る
  - `~/.claude/settings.json` で別の値にしたマシンでは、その値を残す
  - `claude -p` も Plan Mode になり、編集できない。編集させるときは `--permission-mode` を付ける
  - デスクトップアプリの定期タスクは、タスクごとに権限モードを選んでおく。選んでいないと、この設定に従う

| こうしたいとき | 作業 |
|---|---|
| スキルを足す | `skills/<name>/SKILL.md` を置く |
| 公開できないスキル | `MyDotFiles-private/.claude/skills/` に置く（Antigravity にも配るなら `links.txt` に1行） |
| ツールを足す | `links.txt` に配布先を足す |
| 片方のツールだけ、特定マシンだけのルール | `~/.claude/rules/` か `~/.gemini/config/rules/` に直接置く |
| 他人が作ったスキルを使う | `gh skill install --pin <版>`。中身を読んでから入れる |

## 利用枠のガード

Claude の 5 時間枠と 1 週間枠を使い切る前に、新しい作業や編集を止める。Antigravity の枠も測り、Antigravity のワーカーを起動するかの判断に使う（Antigravity 自身の動きは止めない）。本体は `usage-guard/usage-guard.sh`（配布先は `~/.claude/usage-guard/`）で、Claude Code の PreToolUse hook として動く。

| 段階 | 5h | 7d | 止めるもの |
|---|---|---|---|
| `ok` | 75% 未満 | 70% 未満 | なし |
| `low` | 75% 以上 | 70% 以上 | なし（orca-task で並行を減らす） |
| `no-new-work` | 90% 以上 | 85% 以上 | worktree の作成、ワーカーとサブエージェントの起動 |
| `stop` | 95% 以上 | 95% 以上 | 上に加えて、編集とコミット（Claude だけ。`.handoff/` への書き込みは除く） |

- 値は `claude -p /usage`（モデルを呼ばない）と `agy usage --json` から取る。`/usage` の文章の形式は公開されていないので、変わると読めなくなる。そのときは `unknown` になり、止めない
- キャッシュは `~/.cache/agent-usage/`。hook は 5 分より古いと裏で取り直し、15 分より古い値は `unknown` として扱う
- リセットが近い枠は使い切る。5h は残り 30 分未満、7d は残り 24 時間未満の枠を段階の計算から外す（枠ごと）。残り時間は `/usage` の経過時間（`2h 41m of 5h`、`day 1 of 7`）と `agy` の `reset_time` から出す。読めなければ外さない
- 7d は、これまでの平均の使い方でリセットより早く尽きる見込みなら、`status` と理由文で知らせる（使用率 10% 未満では出さない）。知らせるだけで、止める条件は増えない
- Claude を止める理由文では、Antigravity の Claude/GPT 枠に余裕があれば、Antigravity のワーカーを Claude のモデルで動かす手を添える
- 今の段階は `agent-usage status`（または `bash ~/.claude/usage-guard/usage-guard.sh status`）で見る。`~/bin/agent-usage` がない環境では `setup.sh` を流し直す
- 枠ごとに止めるのをやめるには `agent-usage disable <claude|antigravity|all> [5h|7d]`、戻すには `agent-usage enable ...`。`~/.cache/agent-usage/disabled.json` に `{"claude": {"7d": true}, "antigravity": true}` の形で持つ。壊れた値は off とみなさない
- 全体を off にするには `~/.cache/agent-usage/disabled` を作るか、`USAGE_GUARD=off` で Claude Code を起動する。`disabled` は `agent-usage enable all` で消える
- 止めるのをやめるかの判断はユーザーがする
- 止めるのは目安。`$(...)` や `bash -c` の中、`sed -i` での編集は見ない
- Windows は対象外（hook をマージしない）
- Orca の中のセッションには、Orca が `~/.claude/settings.json` を同期した後に入る

## force push の確認

`git push --force-with-lease` は、自分の open な PR のブランチを更新するときだけ、確認なしで通す。本体は `force-push-guard/force-push-guard.sh`（配布先は `~/.claude/force-push-guard/`）で、Claude Code の PreToolUse hook として動く。権限の `ask` は hook の返事に関係なく確認を出すので、`ask` には置かない。

- 確認を省くのは、次をすべて満たすとき。1 つでも外れるか、調べられない（`gh` の失敗や 8 秒の時間切れなど）ときは確認を出す
  - 現在のブランチがデフォルトブランチではない
  - push 先が、現在のブランチと同じ名前のブランチだけ（`push.default` などの設定も見る）
  - そのブランチに、自分が作った open な PR がある（GitHub だけ）
- 満たしても許可を返すのではなく、何も返さない。auto モードの判定や、ほかの権限ルールはそのまま働く
- 読み解くのは `git push ...` と `git -C <dir> push ...`、その前に `cd <dir> &&` が付いた形だけ。後ろに別のコマンドが続くのはよい。前に別のコマンドがある、変数や `$(...)` を使うなどの形は確認を出すので、push は単独で実行する
- コミットメッセージなどの文中に書いただけなら確認は出ない。ただし、ヒアドキュメントや `$(...)` の中に `git push --force-with-lease` と書くと確認が出る
- hook が動かないときも確認を出し、hook の時間切れでは実行を止める（`onFailure`）
- `--force` と `-f` は、これまでどおり権限の `deny` で止める
- PowerShell ツールと Windows は hook の対象外。`ask` が残るので、毎回確認が出る

## ルールを足す・削る基準

`AGENTS.md` は毎セッション読み込まれる。40行以内（CI で確認）。

- 足すのは、2回以上直したことだけ。足すときは何かを消せないか見る
- 権限設定で止められるなら設定へ、手順ならスキルへ、1リポジトリの話ならそのリポジトリへ
- 「禁止」と書くなら、例外と理由も書く。「重要」「必ず」で強調しない
- モデルの世代が変わったら `/doctor prompt-audit` で古い記述や矛盾を洗い出す。`/skill-doctor` はスキルごとの利用回数と文脈コストを出す（SKILL.md の lint ではない。構造検査は `claude plugin validate ai`）。どちらも組み込みコマンドなので、エージェントからは起動できない

## Antigravity の権限（手動で設定）

保存先が公開されていないため、自動では書き込まない。Windows と WSL のそれぞれで、Settings > General > Global Permissions に登録する。
パスの `<home>` はホームの絶対パスに置き換える（`~` は展開されない可能性がある）。

| リスト | ルール |
|---|---|
| Deny | `command(git push --force)` `command(git push -f)` `command(gh repo delete)` `command(git commit --no-verify)` `command(git commit -n)` `command(git push --no-verify)` `read_file(<home>/.ssh)` `read_file(<home>/.aws)` `read_file(<home>/.gnupg)` |
| Ask | `command(git push --force-with-lease)` `command(git reset --hard)` `command(git clean)` |

コマンドのルールは書式の一致で判定するので、事故防止用であり、完全な防御ではない。

Claude Code の Plan Mode に当たる設定:

- CLI: `/config` の Agent Mode（`agentMode`）を `plan` にする
- アプリ: 既定のモードを変える設定は公式文書に見当たらない。会話を始めるときに Planning を選び、Settings > General の Plan Review Policy を Always Ask にする
