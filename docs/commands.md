# bin/ のコマンド

`setup.sh` が `bin/` の中身を `~/bin/<名前>` にリンクし、`shell/exports.sh` が `~/bin` に PATH を通す。
そのため **名前だけで呼べる**（`install-tools` だけはリンクされないので、リポジトリから実行する）。

コマンドを足すときは `bin/` に実行権限付きで置いてコミットする。master に入れば、次のシェル起動時に `scripts/setup-links.sh` がリンクを作る（手元で先に使うなら `./scripts/setup-links.sh`）。`bash`/`sh` の shebang が付いていれば `scripts/lint-shell.sh` の対象になる。

## AI エージェント

### `agent-usage`

Claude と Antigravity の利用枠のガード（`ai/usage-guard/usage-guard.sh`）の表示と切り替え。

```sh
agent-usage                # 今の段階を表示（status と同じ）
agent-usage status
agent-usage disable claude         # Claude の枠で止めるのをやめる（5h と 7d の両方）
agent-usage disable claude 7d      # 7d の枠だけやめる
agent-usage enable all             # 全部戻す（全体 off の目印 disabled も消える）
agent-usage -h
```

- 対象は `claude` / `antigravity` / `all`、枠は `5h` / `7d`。状態は `~/.cache/agent-usage/disabled.json`
- 全体を off にするなら `USAGE_GUARD=off` を付けて Claude Code を起動するか、`~/.cache/agent-usage/disabled` を作る
- 段階の表（`ok` / `low` / `no-new-work` / `stop`）と、値の取り方は [../ai/README.md](../ai/README.md) の「利用枠のガード」
- `~/bin/agent-usage` がない環境では `setup.sh` を流し直す。Windows は対象外

### `claude-skill-pack`

`~/.claude/skills/<名前>` を zip にして、claude.ai にアップロードできる形にする。

```sh
claude-skill-pack                    # 引数なしだとスキル名の一覧を出して終わる
claude-skill-pack orca-task          # カレントディレクトリに orca-task.zip
claude-skill-pack orca-task ~/tmp    # 出力先を指定
```

- スキルの正本は `ai/skills/`（公開できないものは `MyDotFiles-private/.claude/skills/`）。claude.ai 側は配布先でしかないので、直すのは正本で、zip を作り直して上げ直す
- スキルの置き場所は `CLAUDE_SKILLS_DIR` で変えられる。`zip` がなければ Python にフォールバックする

### `agy` / `gh` / `codex`

aqua で入れたコマンドを、`AQUA_GLOBAL_CONFIG` が export されていない環境でも動かすためのラッパー（中身は同じファイルで、**自分のファイル名**を実行するコマンド名として使う）。

- Orca が Windows から WSL を呼ぶときのように、PATH と HOME しか渡ってこない環境だと aqua-proxy が設定を見つけられず `command is not found` になる。これを避けるためのもの
- 普段は意識しなくてよい。別のコマンドにも同じ対処が要るなら、`bin/` に同じ内容のファイルをその名前で置く

## GitHub / リポジトリ

### `gh-activity`

自分のコミット・Issue・PR を期間でまとめて Markdown で出す。1 日の区切りは 4:00（JST）。

```sh
gh-activity              # 今日
gh-activity daily -1     # 昨日
gh-activity weekly       # 今週（月曜はじまり）
gh-activity weekly -1    # 先週
gh-activity monthly -1   # 先月
gh-activity -h
```

`gh` の認証と `jq` が要る。コミットは最大 1000 件、Issue と PR は各 10 件まで。日付の計算に GNU の `date -d` を使うので、Linux 向け（macOS 標準の date では動かない）。

### `gh-remote-list`

GitHub のリポジトリ一覧を peco で選び、選んだ URL を標準出力に出す。ほかのコマンドの土台。

```sh
gh-remote-list               # kmdkuk のリポジトリ（アーカイブ済みを除く）
gh-remote-list <owner>       # 別のユーザー・Organization
gh-remote-list --all         # アーカイブ済みも含める
```

`peco` で絞り込む（複数選べる）。以下の `ghq-get` / `gh-browse` はこれを呼んでいるだけなので、引数の意味も同じ。

### `ghq-get`

`gh-remote-list` で選んだリポジトリを `ghq get` で clone する。引数はそのまま `gh-remote-list` に渡る。

```sh
ghq-get
ghq-get <owner>
```

### `ghq-code`

手元の clone を peco で選び、VS Code（`code`）で開く。

### `gh-browse`

`gh-remote-list` で選んだリポジトリを `xdg-open` でブラウザで開く（Linux 向け）。

```sh
gh-browse            # kmdkuk
gh-browse <owner>
```

### `ghq-dump` / `ghq-import`

手元の clone の一覧を書き出し、別のマシンで復元する。

```sh
ghq-dump                 # ~/.ghqlist に書き出す
ghq-dump <ファイル>      # 出力先を変える
ghq-import               # ./.ghqlist を読んでまとめて clone
```

- 書き出すのは github.com の、**公開かつアーカイブ済みでない**リポジトリだけ（private は入らない）
- `ghq-import` が読むのは**カレントディレクトリの** `.ghqlist` なので、`cd ~` してから実行する
- `ghq-dump` は `/tmp/list.graphql` と `/tmp/repoinfo.json` を作業用に使い、出力先のファイルを作り直す

### `ghq-update-all`

`ghq list` のリポジトリを `ghq get --update --parallel` でまとめて更新する。

## Git

### `git-review`

PR の差分を、コミットを作らずに作業ツリーに展開して読む。

```sh
git-review <見たいブランチ> [ベース=main]
```

- ベースブランチに checkout し、`merge --no-commit --no-ff` してから `git reset` する。**差分が未ステージで残るので、読み終わったら自分で片付ける**（`git checkout .` など）
- ベースの既定は `main`。master のリポジトリでは第 2 引数に `master` を渡す

### `git-simpleupdate`

全部ステージして、署名付きでコミットして push する。dotfiles や雑なメモ用。

```sh
git-simpleupdate                 # メッセージは "update"
git-simpleupdate "<メッセージ>"
```

`git add -A` → `git commit -s -m` → `git push origin` をそのまま実行する。レビューのあるリポジトリでは使わない。

## tmux

### `tmux-two` / `tmux-three`

tmux のセッションの中で実行して、ペインを 2 分割 / 3 分割し、下のペインを 15 行縮めて上に戻る。

## セットアップ・ツール

### `install-tools`

`setup.sh` の中からツールを入れる部分。**`~/bin` にはリンクされない**ので、リポジトリから実行する。

```sh
./bin/install-tools
```

- Ubuntu なら apt の基本パッケージ → aqua（なければ公式インストーラで導入）→ `aqua i -l -a` → rustup と `cargo binstall`（jj-cli）→ macOS なら Homebrew と `home/.Brewfile`
- Homebrew は最後に回してあり、失敗しても CLI の導入は終わっている（警告だけ出る）
- aqua-installer の固定（コミット + `# vX.Y.Z` のコメント）がずれていないかは `scripts/check-installer-checksum.sh` が見る

### `check-required-tools`

`ghq`、`peco`、`starship`、`hub`、`gh`、`docker` のうち、PATH にないものを並べる。何も出なければ揃っている。

### `install-nerdfont`

Nerd Fonts の SourceCodePro を入れる。**カレントディレクトリに `nerd-fonts` を clone して、終わったら消す**ので、書いてよい場所で実行する。
Windows のフォントは `windows/scripts/install-fonts.ps1`。
