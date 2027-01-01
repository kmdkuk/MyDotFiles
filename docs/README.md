# docs

このリポジトリが用意しているコマンドとスクリプトの使い方。名前を思い出せないときはここから引く。

- [commands.md](commands.md): `bin/` の自作コマンド（`~/bin` にリンクされ、そのまま名前で呼べる）
- [scripts.md](scripts.md): `scripts/` と `windows/scripts/` の管理・検証スクリプト（リポジトリから実行する）

ほかの場所にある説明:

| 知りたいこと | 見る場所 |
|---|---|
| セットアップ、ディレクトリ構成、パッケージマネージャの方針、Mac の手順 | [../README.md](../README.md) |
| AI エージェント（Claude Code / Antigravity / Codex）への配布、スキル、利用枠のガード | [../ai/README.md](../ai/README.md) |
| このリポジトリでの作業のルール（言語、検証、落とし穴） | [../AGENTS.md](../AGENTS.md) |
| シェルのエイリアスと関数（`ll`、`g`、`kc`、`ghq-cd`、`build` など） | `shell/aliases.sh`、`shell/functions/`、`shell/utils.sh` |

## 一覧（よく使う順ではなく用途別）

| 用途 | コマンド |
|---|---|
| AI の利用枠を見る・止めるのをやめる | `agent-usage` |
| スキルを claude.ai に上げる zip にする | `claude-skill-pack` |
| GitHub の自分の活動をまとめる | `gh-activity` |
| リポジトリを選んで clone / 開く | `ghq-get`、`ghq-code`、`gh-browse`、`gh-remote-list` |
| 手元の clone をまとめて更新・書き出し・復元 | `ghq-update-all`、`ghq-dump`、`ghq-import` |
| PR の差分を手元で読む | `git-review` |
| 雑にコミットして push する | `git-simpleupdate` |
| tmux のペインを分ける | `tmux-two`、`tmux-three` |
| 足りないツールを知る・入れる | `check-required-tools`、`install-tools`、`install-nerdfont` |
| 設定が正しく配られているか確かめる | `scripts/verify.sh`、`scripts/setup-ai.sh --check` |
| リンクを作り直す | `scripts/setup-links.sh` |
| シェルの起動時間を測る | `scripts/benchmark.sh` |
