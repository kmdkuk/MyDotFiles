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

- **aqua**: 基本的なパッケージマネージャ。Linux と同じ `aqua.yaml` を使い、Intel と Apple Silicon で手順を分けない。
- **手動インストール**: aqua でまかないきれないもの（GUI アプリ、フォント、GNU ツール）。[手動インストールが必要なもの(Mac)](#手動インストールが必要なものmac) を参照。

Homebrew は使わない。公式インストーラが Intel Mac を受け付けず、[Intel Mac での動作自体も 2027-09-01 に削除される予定](https://docs.brew.sh/Support-Tiers)のため。すでに入っている Homebrew はそのままでもよい（`shell/exports.sh` を読むシェルでは aqua のコマンドが優先される）。

#### Mac の事前準備

- Command Line Tools（git とコンパイラ）を入れる: `xcode-select --install`
- Apple Silicon では Rosetta 2 も入れる: `softwareupdate --install-rosetta`。aqua で入る `exa`、`hub`、`git-bump` に arm64 版がなく、Intel 版が入るため（`ls` は `exa` の別名なので、ないと `ls` も動かない）

### 手動インストールが必要なアプリ(Windows)

winget/choco/scoop のどれにも存在しないため、Windows再セットアップ時は以下を手動で入れ直す。

- **LDPlayer**: <https://www.ldplayer.net/> から公式インストーラーを取得してインストール。
- **AVerMedia GC551(GC550 PLUS)ドライバ**: <https://www.avermedia.co.jp/product-detail/GC551> の「GC550 PLUS ドライバ(PC版)」をダウンロードしてインストール。

### 手動インストールが必要なもの(Mac)

再セットアップ時は、必要なものを公式サイトから入れる。チップ別に配布されているものは、使っている Mac に合うほうを選ぶ。

GUI アプリ:

- **1Password**: <https://1password.com/downloads/mac>
- **Discord**: <https://discord.com/download>
- **Docker Desktop**: <https://docs.docker.com/desktop/setup/install/mac-install/>
- **Google Chrome**: <https://www.google.com/chrome/>
- **iTerm2**: <https://iterm2.com/downloads.html>
- **Karabiner-Elements**: <https://karabiner-elements.pqrs.org/>
- **Notion**: <https://www.notion.com/desktop>
- **Obsidian**: <https://obsidian.md/download>
- **Spotify**: <https://www.spotify.com/download/mac/>
- **Steam**: <https://store.steampowered.com/about/>
- **TripMode**: <https://tripmode.ch/>
- **Visual Studio Code**: <https://code.visualstudio.com/Download>

フォント:

- **HackGen Console NF**: <https://github.com/yuru7/HackGen/releases> の `HackGen_NF_*.zip` を展開し、`.ttf` を `~/Library/Fonts` に置く。

GNU ツール（なくてもこのリポジトリの設定は読み込める。必要なときだけソースから入れる）:

- **bash**: <https://ftp.gnu.org/gnu/bash/>。macOS 標準は 3.2 で、Bash の Ctrl-R での履歴検索（peco）と bash-completion には新しい版が要る。
- **bash-completion**: <https://github.com/scop/bash-completion/releases>
- **sed**: <https://ftp.gnu.org/gnu/sed/>。`gsed` があれば `sed` の別名になる。
- **coreutils**: <https://ftp.gnu.org/gnu/coreutils/>

配布されている tar.xz か tar.gz を展開し、その中で次を実行すると `/usr/local` に入る。sed と coreutils は、macOS 標準のコマンドを隠さないように `g` を付けて入れる。

```sh
# bash, bash-completion
./configure && make && sudo make install
# sed, coreutils
./configure --program-prefix=g && make && sudo make install
```

VS Code の拡張機能（先に VS Code のコマンドパレットで `Shell Command: Install 'code' command in PATH` を実行する）:

```sh
while read -r ext; do code --install-extension "$ext" </dev/null; done <<'EOF'
christian-kohler.path-intellisense
cocopon.iceberg-theme
donjayamanne.githistory
eamodio.gitlens
emilast.logfilehighlighter
esbenp.prettier-vscode
formulahendry.auto-close-tag
github.vscode-pull-request-github
golang.go
gruntfuggly.todo-tree
ibm.output-colorizer
iliazeus.vscode-ansi
jduponchelle.rainbow-end
mark-wiemer.vscode-autohotkey-plus-plus
mechatroner.rainbow-csv
mosapride.zenkaku
ms-azuretools.vscode-containers
ms-ceintl.vscode-language-pack-ja
ms-dotnettools.vscode-dotnet-runtime
ms-vscode-remote.remote-containers
ms-vscode-remote.remote-ssh
ms-vscode-remote.remote-ssh-edit
ms-vscode-remote.remote-wsl
ms-vscode.powershell
ms-vscode.remote-explorer
ms-vsliveshare.vsliveshare
oderwat.indent-rainbow
pkief.material-icon-theme
redhat.vscode-yaml
shardulm94.trailing-spaces
streetsidesoftware.code-spell-checker
sumneko.lua
tamasfe.even-better-toml
usernamehw.errorlens
vscode-icons-team.vscode-icons
vscodevim.vim
wayou.vscode-todo-highlight
wraith13.bracket-lens
xadillax.viml
yzhang.markdown-all-in-one
EOF
```
