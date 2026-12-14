---
name: agent-ready
description: リポジトリを AI agent 向けに整備する。初めて整えるときも、途中で見直すときも使う。AGENTS.md などの文書、検証コマンド、編集直後の hook、Lefthook、CI、worktree で動くセットアップを扱う。
disable-model-invocation: true
---

# AI agent が働けるリポジトリにする

決まりは文章でお願いするより、検証コマンド・hook・Lefthook・CI で機械的に守る。個人開発で元が取れる範囲にとどめる。

## 進め方

初回も2回目以降も同じ。

1. 読む: README、ビルド・テスト・lint の定義、CI、`aqua.yaml`、AGENTS.md / CLAUDE.md / GEMINI.md / `.claude/`、ほかのツールのルール（`.agent/` `.cursor/` など）、`docs/`
2. 一覧にする: 段階1の不足と、段階2の根拠（実際に見つけたものだけ）。足すものだけでなく減らすものも挙げる。動かないコマンド、切れたリンク、lint で守れるようになった決まり、コードとほぼ同じ長さになった地図ページなど
3. 承認を得る: 作る・直すファイル、移し先、乗り換えで失うものを示してから着手する。既存の内容は黙って捨てない
4. 整える
5. 確かめる: AGENTS.md に書いたセットアップと検証を実際に実行する。実行できなかった項目と、変更前から失敗している項目は、直さずにそう報告する
6. 次の一手を最大3つ提案する

すでに動いている仕組みは、この型に合わせるだけの目的で作り替えない。例外は lint と整形で、軽量なものへの乗り換えを提案する。

## どこまでやるか

| 段階 | 内容 | 扱い |
|---|---|---|
| 1 土台 | AGENTS.md と CLAUDE.md、worktree で動くセットアップ、検証コマンド1つ、lint・整形・型・テスト、編集直後の hook（TypeScript / JavaScript と Python）、Lefthook、CI、ADR | 標準で整える |
| 2 必要になったら | 下の表 | 根拠が見つかったときだけ提案する |
| 3 大規模向け | 進捗ファイルと起動ルーチン、ADR からのルール自動生成や1対1の強制、別モデルへの修正の委任、掃除役の agent、複数 agent の並列、効果の定量測定 | やらない |

段階2に進むきっかけ:

| きっかけ | 足すもの |
|---|---|
| 1つの変更のために多くのファイルを読む必要がある | `docs/ai/` の地図ページ |
| 同じミスを2回直した | テスト、だめなら lint ルール。エラー文に直し方を書く |
| 手で編集してはいけない生成物がある | 編集を止める PreToolUse hook（exit 2 で、作り直すコマンドを stderr に出す） |
| 検証せずに完了と報告された | Stop hook（`stop_hook_active` を確認して無限ループを防ぐ） |
| 画面の崩れがテストをすり抜けた | Playwright。最初は手元だけ、CI には安定してから |
| 特定の領域だけの決まりが増えた | `.claude/rules/`（`paths` 付き） |
| 並行作業でポートやクラスタ名がぶつかる | 実行環境の隔離（[references/isolation.md](references/isolation.md)） |

`.claude/rules/` は Claude Code しか読まない。本体は `docs/` に置き、rules には要点と `docs/` へのリンクだけを書く。

hook は Lefthook と違ってツールごとの仕組みなので、入れるときは使っているツールの公式文書で現行の仕様を確かめる。

## AGENTS.md

毎回読み込まれるので40行以内にする。各行は「消したら AI が間違えるか」で残すか決める。概要、ディレクトリ一覧、一般的な心得、lint で守れる決まりは書かない。

書くもの:

- セットアップと検証のコマンド。検証が作業ツリーのファイルを書き換えるなら、そう書く
- 毎回守る決まり: 言語、パッケージ管理、依存の向き、手で編集しない生成物と作り直すコマンドなど、コードからは分からないもの
- Lefthook を使うなら「hook が失敗しても `--no-verify` で回避せず、原因（PATH など）を直す」
- 文書への案内。**そのディレクトリがあるときだけ**書き、作る・なくす変更と同時に足し引きする（[references/docs.md](references/docs.md)）

`CLAUDE.md` は `@AGENTS.md` の1行にする。AGENTS.md だけでも読まれる場面は多いが、読まれないセッションがあるので必ず置く。すでに本文がある場合は、共通の内容を AGENTS.md へ移す案を出し、承認を得てから移す。Claude Code だけの指示は CLAUDE.md に残す。

## 詳しい決まり

作業する分だけ読む。

- [references/checks.md](references/checks.md): 検証コマンド、lint と整形、ツールの入れ方、編集直後の hook、Lefthook、CI
- [references/docs.md](references/docs.md): 文書の使い分け、書式、更新手順、ADR、既存の `docs/`
- [references/isolation.md](references/isolation.md): worktree で動かす準備、実行環境の隔離
