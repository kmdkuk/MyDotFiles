# 検証コマンド、lint と整形、編集直後の hook、Lefthook、CI

## 検証コマンド

- 1つにまとめる。`make check` や `pnpm check` など、リポジトリの慣習に合わせる
- 開発するすべての OS で動くようにする。`make` や aqua がない環境もあるので、使えるかを先に確かめ、なければ入れることを一覧に挙げる
- 未コミットの変更があっても通ること。`git diff --exit-code` のような差分の確認は CI 専用に分ける
- 最初に自動修正と整形をし、そのあと lint・型・テストを実行する
- 残った違反はファイル・行・ルール名が分かる形で出す。自作のルールやテストは、エラー文に直し方を書き、関連する ADR があればパスも書く（例: `See docs/adr/NNNN-xxx.md`）。成功した検査の出力は短くする
- 違反はルールを無効化して通さず、直して再実行する。同じ違反が直らないときは、試したことを添えて報告する

| ツール | 自動修正（手元） | 検査だけ（CI） |
|---|---|---|
| Oxlint | `oxlint --fix --deny-warnings` | `oxlint --deny-warnings` |
| Biome | `biome format --write` | `biome format` |
| golangci-lint | `golangci-lint run --fix`、`golangci-lint fmt` | `golangci-lint run`、`golangci-lint fmt --diff` |
| Ruff | `ruff check --fix`、`ruff format` | `ruff check`、`ruff format --check` |

- pre-commit も自動修正の列を使う。ただし golangci-lint の `run` には `--fix` を付けない（[Lefthook](#lefthook)）
- 順番は lint の自動修正、整形、検査。自動修正で崩れた書式を整形で直せる
- 安全な自動修正だけを使う。Ruff の `--unsafe-fixes` や Oxlint の `--fix-dangerously` は標準にしない
- golangci-lint の `run` は有効にした formatter の崩れも報告するが、解析したパッケージのファイルだけが対象。ビルドタグで外れたファイルに備えて `fmt --diff` も実行する
- `oxlint` は警告だけなら成功するので、手元でも CI でも `--deny-warnings` を付ける。ESLint からの乗り換えでは基準が厳しくなるので、提案に書く
- コマンドの書き方は、導入する版の `--help` で確かめる

## lint と整形の選び方

| 言語 | lint | 整形 |
|---|---|---|
| TypeScript / JavaScript | Oxlint | Biome（整形だけ使い、lint は切る） |
| Go | golangci-lint | gofumpt（golangci-lint の formatter として実行） |
| Python | Ruff | Ruff |

- 新しく入れるときはこの表に従う。表にない言語は、その時点の公式情報を見て軽量なものを提案する
- 別のものを使っているときは、勝手に替えずに乗り換えを提案する。なくなるルール、代わりの手段、整形で変わる量を添える
- 設定は `@oxlint/migrate`（ESLint から）と `biome migrate prettier`（Prettier から）で移す。整形だけの差分は、ほかの変更と分ける。導入時に全体を一度整形してコミットする。しないと、検証のたびに無関係なファイルが書き換わる。移行で作られた設定は、`$schema` のパスなどが実際の入れ方に合うか直す
- `biome init` の既定値をそのまま使わない。インデントなどは今のコードに合わせ、`linter` と `assist` を無効にして、差分の量を確かめる
- Oxlint に移せないルール（自作ルールなど）があれば、ESLint をそのルール専用に残し、検証コマンドと CI で動かす。Oxlint で ESLint のプラグインを動かす機能は、安定版になるまで前提にしない
- Biome の整形対象は公式の対応表で確かめる。正式対応の種類は Biome に任せ、初めて整形する種類が増えるときは差分の量を示す。実験的か対象外の種類は、すでに整形しているなら今の formatter をその種類専用に残し、していないなら触らない
- 1つの種類を2つの formatter に担当させない。生成物と lockfile は対象から外す

## ツールの入れ方

aqua で版を固定する。

| 入れる場所 | 対象 |
|---|---|
| リポジトリの `aqua.yaml` | 検証コマンド・Lefthook・CI・ビルドで使うもの |
| グローバル（`~/MyDotFiles/.config/aquaproj-aqua/aqua.yaml`） | リポジトリの検証に関係なく、手元で共通に使うもの |

- 迷ったらリポジトリ側に入れる。グローバルにしかないツールに、リポジトリの検証を頼らせない
- ESLint とそのプラグイン、TypeScript、Vitest、Playwright など、コードと一緒に `package.json` で解決するものは lockfile で固定する
- `npx` や `go install ...@latest` のような版を固定しない実行を、検証に使わない。移行ツールのように一度だけ使うものは、版を指定する
- チェックサムを検証するリポジトリでは、`supported_envs` に `windows/amd64` を含める
- 版の更新は Renovate に任せる
- ツールを足して aqua が版を解決できないときは、`aqua.yaml` のレジストリの `ref` を上げる

## 編集直後の hook

Claude Code の PostToolUse hook で、編集したファイルをすぐ自動修正・整形し、残った違反だけを返す。Claude Code が編集中に早く気づくためのもので、Lefthook の代わりにはならない。Lefthook は Codex・Antigravity・人にも効くコミット時の関門なので、両方入れる。

| 言語 | hook でやること |
|---|---|
| TypeScript / JavaScript | `oxlint --fix` → `biome format --write` → `oxlint --deny-warnings` |
| Python | `ruff check --fix --unfixable F401` → `ruff format` → `ruff check` |
| Go | `golangci-lint run` は入れない（ファイル単体では型を解決できない）。入れるなら `golangci-lint fmt` だけにし、残りは Lefthook と検証コマンドに任せる |

- 検査は整形のあとに行う。先に検査すると、返す行番号が整形後のファイルとずれる
- 未使用の import は自動で消さない。import を足してから使う、という2回の編集の間に消えてしまう。Ruff は既定で消すので `--unfixable F401` を付ける
- 対象は `Edit|Write` で編集したファイル1つだけ。拡張子で絞り、生成物とリポジトリの外のファイルは飛ばす
- 違反がなければ何も出さない。残った違反は終了コード0で、`hookSpecificOutput.additionalContext` に入れて返す。aqua は失敗時に自分のログを stderr に出すので、ツールの stdout を優先して返す
- ツールを起動できないときは黙って通さず、検査していないことを返す
- 設定は `.claude/settings.json`、スクリプトは `.claude/hooks/` に置いてコミットする。スクリプトはシェルではなく Node や Python などリポジトリで使う言語で書き、`command` と `args` に分けて起動する。この形では `.cmd` を起動できない。ツールは PATH の aqua から呼び、絶対パスを書かない
- セッションの途中で worktree に入ると、`CLAUDE_PROJECT_DIR` は元の場所を指したままになる。ツールは、編集したファイルから `git rev-parse --show-toplevel` で求めたルートで実行する
- `matcher`、入力、返す形式は、導入時に Claude Code の公式文書で確かめる。入れたら、直せる違反と直せない違反を含むファイルを実際に編集させて確かめる
- 別モデルに修正を任せる仕組みは作らない

## Lefthook

- pre-commit はステージしたファイルの自動修正、整形、lint だけにする（数秒以内）。直した分は `stage_fixed: true` でコミットに含める。型検査は速ければ入れる。全テストは検証コマンドと CI に任せる
- golangci-lint は、ステージしたファイルを `fmt` で整形し、`run` は `--fix` なしでパッケージ単位に実行する。ファイル単位では型を解決できず、`--fix` はステージしていないファイルも書き換えうる
- `assert_lefthook_installed: true` にする。既定では、lefthook が見つからないとチェックなしでコミットが通る。このとき出るエラー文は `--no-verify` を案内するので、AGENTS.md に回避しないと書く
- `lefthook install` は clone ごとに必要。セットアップのコマンドに入れる
- Windows と WSL では clone を分ける。hook には導入した OS の実行ファイル名とパスが書き込まれ、worktree は元の clone と `.git/hooks/` を共有する
- `glob` の `**` は、既定では直下のファイルに一致しない。必要なら `glob_matcher: doublestar` を使う

## CI

- 書く前に、そのリポジトリでジョブが動くかを確かめる。private リポジトリでは GitHub-hosted の実行枠が切れていてジョブが開始すらしないことがあり、self-hosted runner はリポジトリ単位の登録なので別のリポジトリのものは使えない（`gh api repos/<owner>/<repo>/actions/runners`）。どちらも使えなければ、CI の代わりに Lefthook で守るかをユーザーに聞く
- 検証コマンドと同じ内容を、書き換えなしで実行する。pre-commit は回避できるので、最後の砦は CI
- lint や Lefthook の設定を緩めてエラーを消さない。緩めるときは理由を設定ファイルのコメントに書き、方針ごと変えるなら ADR にする
