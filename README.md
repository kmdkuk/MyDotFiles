# MyDotFiles

[![daily](https://github.com/kmdkuk/MyDotFiles/actions/workflows/daily.yaml/badge.svg)](https://github.com/kmdkuk/MyDotFiles/actions/workflows/daily.yaml)

一応そのまま、setup を流すことができるように公開しているが、セキュリティ的に自己責任・非推奨。

Linux / macOS

macOS は先に [Mac の事前準備](#mac-の事前準備) を済ませる。

```bash
$ curl -sSLf setup.kmdk.uk | bash
# or
$ curl -sSLf setup.kmdk.uk/setup.sh | bash
```

Windows

```powershell
Invoke-Expression ((New-Object System.Net.WebClient).DownloadString('https://setup.kmdk.uk/setup.ps1'))
```

## benchmark

```sh
# 通常計測（5回実行して平均を表示）
bash scripts/benchmark.sh
# 回数指定
bash scripts/benchmark.sh --count 10
# 詳細プロファイリング（ボトルネック解析）
bash scripts/benchmark.sh --profile
# -> profile.log の生成と解析結果を表示
```

2026/01/13

```sh
Analyzing profile log...
Total entries: 884
Total duration: 0.4139s
```

## ディレクトリ構成

このリポジトリは以下のルールでディレクトリを構成しています。

- **home**: ホームディレクトリ直下に配置される設定ファイル（dotfiles）。`setup.sh` 等で `$HOME` にシンボリックリンクが作成される設定ファイル群です（例: `.bashrc`, `.vimrc`）。
- **.config**: XDG Base Directory Specification に準拠した設定ファイル群（例: `nvim`, `fish`, `starship`）。`$HOME/.config` に展開されます。
- **bin**: 自作スクリプトやユーティリティツール。パスを通すことでコマンドとして更に使用できます。
- **ai**: AI エージェント（Claude Code、Antigravity、Codex）に配るルール、スキル、権限の正本。詳しくは [ai/README.md](ai/README.md)。
- **shell**: シェル（Bash/Zsh）の共通設定、エイリアス、関数定義など分散管理されたシェルスクリプト群。
- **app**: アプリケーションごとの固有設定（例: `iterm2`）。Windows 用の設定とスクリプトは `windows/app` 内の各アプリフォルダに移動しました。
- **scripts**: このリポジトリ自体の管理やセットアップ、ベンチマークに使用するスクリプト（シェルスクリプト）。Windows 用管理スクリプトは `windows/scripts` に移動しました。
- **windows**: Windows 環境固有の設定ファイル、アプリケーション設定・スクリプト(`app`)、管理スクリプト(`scripts`)。

## パッケージマネージャー利用ポリシー

### Windows

- **winget**: 基本的なパッケージマネージャ。GUI アプリケーション
- **chocolatey**: winget ではまかないきれないもの
- **scoop**: 開発環境に必要な CLI

アプリ自身にアップデート機能があるもの（Claude、Chrome、Discord、VSCode など）は、なるべく winget で入れる。scoop で入れるとアプリの自己更新と `scoop update` が競合し、バージョンのずれや persist まわりの不整合が起きやすいため。

### Linux

- **aqua**: 基本的なパッケージマネージャ。なるべくこれで完結させる。
- **apt**: aqua でまかないきれないもの。その他 Linux distribution では、システムのパッケージマネージャを利用する。

### Mac

- **aqua**: CLI の基本的なパッケージマネージャ。Linux と同じ `aqua.yaml` を使う。
- **brew**: aqua でまかないきれないもの（GUI アプリ、フォント、GNU ツール、VS Code の拡張機能）。`home/.Brewfile` で管理する。
- **手動インストール**: brew で入らなかったもの。`setup.sh` は brew の失敗では止まらず、警告だけを出す。足りないものは各公式サイトから入れる。

#### Mac の事前準備

- Command Line Tools（git とコンパイラ）を入れる: `xcode-select --install`
- Apple Silicon では Rosetta 2 も入れる: `softwareupdate --install-rosetta`。aqua で入る `exa`、`hub`、`git-bump` に arm64 版がなく、Intel 版が入るため（`ls` は `exa` の別名なので、ないと `ls` も動かない）

#### Intel Mac の brew

Homebrew の公式インストーラは Intel Mac を受け付けないので、`bin/install-tools` が `/usr/local/Homebrew` に git で取得して入れる。公式には案内されていない方法で、次の制約がある。

- GNU ツール（bash、bash-completion、coreutils、gnu-sed）は Intel では入れない。bash と coreutils に Intel 用のビルド済みパッケージがなく、依存する gettext や openssl などのビルドに長くかかるため。必要なら `brew install <名前>` を手動で実行する
- [2027 年 9 月以降に、Intel Mac での動作自体が削除される予定](https://docs.brew.sh/Support-Tiers)。それ以降は brew の分を手動インストールに切り替える。CLI は aqua なので影響を受けない

### 手動インストールが必要なアプリ(Windows)

winget/choco/scoop のどれにも存在しないため、Windows再セットアップ時は以下を手動で入れ直す。

- **LDPlayer**: <https://www.ldplayer.net/> から公式インストーラーを取得してインストール。
- **AVerMedia GC551(GC550 PLUS)ドライバ**: <https://www.avermedia.co.jp/product-detail/GC551> の「GC550 PLUS ドライバ(PC版)」をダウンロードしてインストール。
