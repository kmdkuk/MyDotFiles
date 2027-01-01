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

## 使い方のドキュメント

自作コマンドと管理スクリプトの使い方は [docs/](docs/README.md) にまとめている。

- [docs/commands.md](docs/commands.md): `bin/` のコマンド（`agent-usage`、`gh-activity`、`ghq-get` など）
- [docs/scripts.md](docs/scripts.md): `scripts/` と `windows/scripts/` のスクリプト（検証、配布、計測）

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
- **bin**: 自作スクリプトやユーティリティツール。パスを通すことでコマンドとして更に使用できます。使い方は [docs/commands.md](docs/commands.md)。
- **ai**: AI エージェント（Claude Code、Antigravity、Codex）に配るルール、スキル、権限の正本。詳しくは [ai/README.md](ai/README.md)。
- **docs**: `bin` のコマンドと `scripts` のスクリプトの使い方。入口は [docs/README.md](docs/README.md)。
- **shell**: シェル（Bash/Zsh）の共通設定、エイリアス、関数定義など分散管理されたシェルスクリプト群。
- **app**: アプリケーションごとの固有設定（例: `iterm2`、`tabby`）。Windows 用の設定とスクリプトは `windows/app` 内の各アプリフォルダに移動しました。
- **scripts**: このリポジトリ自体の管理やセットアップ、ベンチマークに使用するスクリプト（シェルスクリプト）。使い方は [docs/scripts.md](docs/scripts.md)。Windows 用管理スクリプトは `windows/scripts` に移動しました。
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
- **brew**: aqua でまかないきれないもの（GUI アプリ、フォント、GNU ツール）。`home/.Brewfile` で管理する。
- **手動インストール**: brew で入らなかったもの。`setup.sh` は brew の失敗では止まらず、警告だけを出す。足りないものは各公式サイトから入れる。

#### Mac の事前準備

- Command Line Tools（git とコンパイラ）を入れる: `xcode-select --install`
- Apple Silicon では Rosetta 2 も入れる: `softwareupdate --install-rosetta`。aqua で入る `exa`、`hub`、`git-bump` に arm64 版がなく、Intel 版が入るため（`ls` は `exa` の別名なので、ないと `ls` も動かない）

#### Mac の設定

`setup.sh` が `scripts/setup-macos.sh` を呼び、次の設定をする。設定だけをやり直すときは、このスクリプトを単独で実行する。

- Dock: 固定したアイコンと最近使ったアプリを消し、起動中のアプリだけにする。アイコンは最小サイズにし、使わないときは自動で隠す（画面の下端にポインタを置くと出る）。**あとから手で固定したアイコンも、次の実行で消える**
- デスクトップ: アイコンとウィジェットを隠す（ファイルは消えず、Finder から開ける）
- キーボード: `Ctrl+Space` の入力ソース切り替えを止め、Raycast の起動に使う
- 入力ソース: Google 日本語入力が有効なら、標準の日本語入力を外す
- Karabiner-Elements: `~/.config/karabiner` をこのリポジトリへのリンクにする（CapsLock を Ctrl に、左右の ⌘ の単独押しを英数・かなにする）。もとのディレクトリは `karabiner.backup-<日時>` に残る
- Tabby: テーマを Iceberg に、フォントを HackGen Console NF にする（`app/tabby/config.yaml` の項目だけを上書きする）。Tabby の起動中は変更しない

macOS の制限でスクリプトにできないので、手で行うもの:

- Karabiner-Elements: 案内に従って、ドライバ機能拡張、入力監視などを許可する
- Raycast: 初回起動の案内を進め、アクセシビリティとログイン時の起動を許可する
- Raycast のウィンドウ操作: 設定の「Extensions」で「Window Management」の各コマンドの「Record Hotkey」に、次のキーを割り当てる（ホットキーは暗号化された DB に保存されるので、スクリプトからは書けない）
  - `Ctrl+Option+H`: Left Half
  - `Ctrl+Option+L`: Right Half
  - `Ctrl+Option+K`: Maximize
- VS Code: GitHub でログインして設定の同期をオンにする（拡張機能もここで入る）
- Tailscale: 起動して、システム機能拡張と VPN 構成の追加を許可し、ログインする
- Orca: 別のマシンの Orca に Tailscale 経由でつなぐときは、両方を同じ tailnet に入れて、一度だけペアリングする
  - つなぎ先: Settings > Remote Orca Servers の「Share this computer」で「Another device」と Tailscale のアドレス（`100.` で始まる）を選び、リンクを作る
  - この Mac: 同じ画面の「Add server」にリンクを貼る。リンクはパスワードと同じ扱いで、リポジトリに書かない
- Google 日本語入力: 初回だけ、入力ソースを追加するかを macOS が確認するので許可する。有効にならないときは「システム設定 > キーボード > 入力ソース」の「編集」から、日本語の「ひらがな (Google)」を追加し、`scripts/setup-macos.sh` をもう一度実行する。一覧に出てこないときは、ログインし直す

#### Intel Mac の brew

Homebrew の公式インストーラは Intel Mac を受け付けないので、`bin/install-tools` が `/usr/local/Homebrew` に git で取得して入れる。公式には案内されていない方法で、次の制約がある。

- GNU ツール（bash、bash-completion、coreutils、gnu-sed）は Intel では入れない。bash と coreutils に Intel 用のビルド済みパッケージがなく、依存する gettext や openssl などのビルドに長くかかるため。bash は、`setup.sh` とは別に `./scripts/install-bash-macos.sh` で brew から入れる（ビルドに時間がかかる）。ログインシェルにするコマンドは、最後に表示される。ほかは、必要なら `brew install <名前>` を手動で実行する
- [2027 年 9 月以降に、Intel Mac での動作自体が削除される予定](https://docs.brew.sh/Support-Tiers)。それ以降は brew の分を手動インストールに切り替える。CLI は aqua なので影響を受けない

### 手動インストールが必要なアプリ(Windows)

winget/choco/scoop のどれにも存在しないため、Windows再セットアップ時は以下を手動で入れ直す。

- **LDPlayer**: <https://www.ldplayer.net/> から公式インストーラーを取得してインストール。
- **AVerMedia GC551(GC550 PLUS)ドライバ**: <https://www.avermedia.co.jp/product-detail/GC551> の「GC550 PLUS ドライバ(PC版)」をダウンロードしてインストール。
