---
name: init-agent-docs
description: リポジトリに AGENTS.md と CLAUDE.md を作る、または見直す。
disable-model-invocation: true
---

# AGENTS.md の用意

1. ビルド、テスト、lint の定義（package.json、Makefile、CI の設定など）と、既存の CLAUDE.md、AGENTS.md、GEMINI.md を読む
2. `AGENTS.md` には、コードを読んでも分からないことだけを書く
   - 変更後に実行する検証コマンド（実際に実行して確かめたもの）
   - このリポジトリ特有の落とし穴と決まり
   - コミット、PR、Issue、ドキュメントの言語（英語以外の場合）
3. 概要説明、ディレクトリ一覧、一般的な心得は書かない。40行程度までにする
4. `CLAUDE.md` は `@AGENTS.md` の1行だけにする
5. 既にファイルがある場合は上書きせず、差分を示して承認を得る
