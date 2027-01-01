# scripts/ のスクリプト

リポジトリ自体のセットアップ・配布・検証に使う。PATH は通っていないので、リポジトリのルートから実行する。
`setup.sh` / `setup.ps1` が呼ぶものが多く、やり直したい部分だけ単独で実行できる。

## 検証

### `scripts/verify.sh`

セットアップ済みの環境が壊れていないかを通しで確かめる。`setup.sh` を流したあとの環境が前提。

```sh
./scripts/verify.sh
```

見るのは次の順で、ひとつでも欠ければその場で終了コード 1。

1. `scripts/links.sh` の各リンクが本当にシンボリックリンクか
2. `.bashrc` が読み込めるか、`GOPATH` と `DOTFILES_ROOT` が入るか、`ghq-cd` 関数があるか
3. `ai/AGENTS.md` が 40 行以内か（毎セッション読まれるので短く保つ）と `scripts/setup-ai.sh --check`
4. `scripts/test-usage-guard.sh` と `scripts/test-force-push-guard.sh`（macOS では `/bin/bash` で = bash 3.2 で）
5. `scripts/lint-shell.sh`（`NO_INSTALL=1` のときは飛ばす。CI は固定した shellcheck を別のジョブで流すため）

参照するのは `~/MyDotFiles` なので、worktree から実行してもメインの clone を見る。Windows は `./windows/scripts/verify.ps1`。

### `scripts/lint-shell.sh`

リポジトリの bash スクリプトに shellcheck をかける。シェルスクリプトしか触っていないときはこれだけでよい。

```sh
./scripts/lint-shell.sh
```

対象は `*.sh` / `*.bash` と、`bin/` のうち `bash`/`sh` の shebang を持つファイル、`home/.bashrc`、`home/.bash_profile`。
zsh は shellcheck が対応しないので `shell/zsh` を除く。macOS 標準の bash 3.2 でも動く書き方にする。

### `scripts/check-installer-checksum.sh`

`bin/install-tools` が固定している aqua-installer のコミットが、末尾のコメントに書いたリリースのコミットと一致するかを見る（Renovate が両方をまとめて上げる）。

```sh
./scripts/check-installer-checksum.sh
```

### `scripts/test-usage-guard.sh` / `scripts/test-force-push-guard.sh`

`ai/usage-guard/usage-guard.sh` と `ai/force-push-guard/force-push-guard.sh` のテスト。偽の `claude` / `agy` / `gh` を立てるので、実際に API も push も呼ばない。

```sh
./scripts/test-usage-guard.sh
./scripts/test-force-push-guard.sh

# macOS で bash 3.2 を確かめる
/bin/bash ./scripts/test-usage-guard.sh
```

テスト対象は**この実行に使った bash**（`$BASH`）で動くので、bash を選んで実行すればその版を試せる。`jq` が要る。

## 配布・セットアップ

### `scripts/setup-links.sh`

`scripts/links.sh` の一覧と `bin/` のコマンドを `$HOME` にリンクする。`setup.sh` から呼ばれるほか、シェルの起動時にも、`scripts/links.sh` か `bin/` が配布済みのものと変われば自動で実行される（`shell/functions/dotfiles.sh` の `ensure_distributed`）。

```sh
./scripts/setup-links.sh                      # $HOME にリンクを作る
./scripts/setup-links.sh --home <ディレクトリ>  # $HOME の代わりにそこへ作る（試すとき用）
```

- **worktree での注意**: リンク先はスクリプト自身の位置から決まるので、worktree で実行すると worktree を指すリンクになる。試すときは `--home` で一時ディレクトリに作る
- `bin/install-tools` はコマンドではなく `setup.sh` の一部なので、リンクしない
- リンク先に実体のディレクトリがあれば `.backup-<日時>` に退避する
- **消えたコマンドのリンクは消さない**。`bin/` から削ったものは `~/bin` から手で消す
- 配布済みのリビジョンは `~/.cache/dotfiles_links_rev`（`git rev-parse HEAD:scripts/links.sh HEAD:bin`）。一致していれば何もしない。コミットしていない変更は配られないので、試すなら自分で実行する

### `scripts/setup-ai.sh`

`ai/` を AI エージェントの設定先に配る（リンク作成と、Claude Code の権限・環境変数・hook のマージ）。

```sh
./scripts/setup-ai.sh                      # 反映
./scripts/setup-ai.sh --check              # ずれの確認だけ（あれば終了コード 1）
./scripts/setup-ai.sh --home <ディレクトリ>  # $HOME の代わりにそこへ配る（試すとき用）
```

- **worktree での注意**: 配布先のリンクはメインの clone を指すので `--check` は必ず失敗する。一時ディレクトリに `--home` で配ってから、同じディレクトリに `--check --home` をかける

  ```sh
  tmp=$(mktemp -d)
  ./scripts/setup-ai.sh --home "$tmp"
  ./scripts/setup-ai.sh --check --home "$tmp"
  ```
- Linux / macOS（bash 3.2）/ Windows（Git Bash）で動く。Windows からは `windows/scripts/invoke-setup-ai.ps1` の `Invoke-SetupAi` 経由で呼ぶ
- 何をどう配るかの詳細は [../ai/README.md](../ai/README.md)

### `scripts/links.sh`

`scripts/setup-links.sh` と `scripts/verify.sh` が共通で読むリンクの一覧（`リポジトリからの相対パス:$HOME からの相対パス`）。実行するものではなく、リンクを足すときに編集する。
OS ごとの分は `DOTFILES_LINKS_DARWIN` / `DOTFILES_LINKS_LINUX`。

### `scripts/setup-macos.sh`

macOS の設定（Dock、デスクトップ、キーボード、入力ソース、Karabiner-Elements、Tabby）を当てる。`setup.sh` から呼ばれ、設定だけやり直すときは単独で実行する。

```sh
./scripts/setup-macos.sh
```

値が変わったときだけアプリを再起動するので、何度流してもよい。**手で Dock に固定したアイコンは次の実行で消える**。
手で行う必要があるもの（Karabiner の許可、Raycast のホットキーなど）は [../README.md](../README.md) の Mac の節。

### `scripts/enable-google-ime.swift`

Google 日本語入力を有効にし、標準の日本語入力を外す Swift スクリプト。`scripts/setup-macos.sh` が呼ぶ。未インストールなら何もせず終了 0。

### `scripts/install-bash-macos.sh`

Intel Mac に Homebrew の bash を入れる。**ソースからのビルドで長くかかる**ので `setup.sh` からは呼ばれない。

```sh
./scripts/install-bash-macos.sh
```

ログインシェルにするためのコマンド（`/etc/shells` への追記と `chsh`）は、最後に表示される。

## 計測

### `scripts/benchmark.sh`

bash の起動時間を測る。

```sh
bash scripts/benchmark.sh              # 5 回の平均
bash scripts/benchmark.sh --count 10   # 回数を指定
bash scripts/benchmark.sh --profile    # bash -x のトレースを取り、遅い行を解析
bash scripts/benchmark.sh -h
```

`--profile` は `profile.log` を作り、`scripts/analyze_bash_profile.py` で解析して出す（`EPOCHREALTIME` を使うので bash 5.0 以上）。

### `scripts/analyze_bash_profile.py`

`profile.log` を読んで、時間のかかった行を並べる。`benchmark.sh --profile` から呼ばれるが、ログがあれば単独でも動く。

```sh
python3 scripts/analyze_bash_profile.py profile.log
```

## windows/scripts/

PowerShell から実行する。`setup.ps1` が呼ぶものが多い。

| スクリプト | すること |
|---|---|
| `verify.ps1` | Windows 版の検証（リンクと PowerShell プロファイル） |
| `invoke-setup-ai.ps1` | `scripts/setup-ai.sh` を Git Bash で実行する関数 `Invoke-SetupAi`（`-Check` で確認だけ）。`bash` は WSL の起動器なので、git 同梱の bash を探して使う |
| `import-packages.ps1` / `export-packages.ps1` | winget / chocolatey / scoop のパッケージ一覧をまとめて復元・書き出し（実体は `windows/app/<manager>/` の各スクリプト） |
| `install-fonts.ps1` | HackGen Console NF をユーザー単位で入れる（どのパッケージマネージャにもないため公式リリースから。更新するときは先に消す） |
| `invoke-unelevated.ps1` | 管理者シェルから、権限を落として別のスクリプトを実行し、終わるまで待つ（管理者では動かない scoop などのため）。`-ScriptPath <パス> [-TimeoutMinutes 30]` |
| `setup_antigravity_for_wsl.ps1` | Antigravity に VS Code の WSL 拡張をコピーして、WSL につなげるようにする |
