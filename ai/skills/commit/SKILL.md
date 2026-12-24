---
name: commit
description: 変更内容を確認して Conventional Commits 形式のコミットを作る。コミットやコミットメッセージを頼まれたときに使う。
---

# コミット

1. `git status` と `git diff --staged`（何もステージされていなければ `git diff`）を読んでから書く。ブランチ名や Issue タイトルからは推測しない
2. 自分が作っていない変更はステージしない。無関係な変更が混ざるときは分ける
3. `git commit` は単独の呼び出しで実行する。同じ呼び出しにほかのコマンドを並べると、その `-n`（`grep -n` など）が hook の省略（`git commit * -n *`）の禁止ルールに一致して拒否される。push や PR の作成もまとめない

## 形式

```text
<type>(<scope>): <summary>

- 何を変えたか、なぜ変えたか

Refs: #<issue>
BREAKING CHANGE: <内容>
```

- type: feat, fix, refactor, perf, test, docs, build, ci, chore, style, revert。scope は任意
- summary は命令形で50字前後、句点なし
- 本文は箇条書き。影響範囲、移行手順、戻し方があれば書く。`Refs` と `BREAKING CHANGE` は該当するときだけ
- 言語は AGENTS.md の指定に従う
- 検査を無効化するだけで中身の改善がない変更は、コミットする前に指摘する
