# ai/

Claude Code と Antigravity（と Codex）に共通で配る設定の正本。配布先はこのディレクトリへのリンクなので、直すのは必ずこちら。
このディレクトリは、どのツールも自動では読み込まない。

## 配布

`scripts/setup-ai.sh` が `links.txt` に従ってリンクを作り、Claude Code の権限を `~/.claude/settings.json` にマージする。

```bash
./scripts/setup-ai.sh          # 反映
./scripts/setup-ai.sh --check  # ずれの確認だけ
```

- `setup.sh` / `setup.ps1` から呼ばれる。シェル起動時に MyDotFiles を自動 pull した後にも実行される
- Windows では Git Bash で動く。リンクの新規作成には管理者権限（または開発者モード）が要る。作れないときは管理者で `setup.ps1` を実行する
- 同じ場所にある実ファイルは `.bak-<日時>` に退避する（スキルは `skills.bak-<日時>/` へ）。リンクを作れないときも権限は反映し、終了コード 1 で終わる
- 権限は、自分で足した設定は残す。ここから消したルールは配布先からも消える（記録は `~/.claude/.dotfiles-permissions.json`）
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

## ルールを足す・削る基準

`AGENTS.md` は毎セッション読み込まれる。40行以内（CI で確認）。

- 足すのは、2回以上直したことだけ。足すときは何かを消せないか見る
- 権限設定で止められるなら設定へ、手順ならスキルへ、1リポジトリの話ならそのリポジトリへ
- 「禁止」と書くなら、例外と理由も書く。「重要」「必ず」で強調しない
- モデルの世代が変わったら `/doctor prompt-audit` で古い記述や矛盾を洗い出す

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
