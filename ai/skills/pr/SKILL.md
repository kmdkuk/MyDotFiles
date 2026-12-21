---
name: pr
description: ブランチの差分とコミット履歴を確認して Pull Request を作る。PR の作成やタイトル・本文を頼まれたときに使う。
---

# Pull Request

1. `git fetch` してから、`git log origin/<デフォルトブランチ>..HEAD` と `git diff origin/<デフォルトブランチ>...HEAD` を読む。最新のコミットだけでなく全部を反映する
2. リポジトリに PR テンプレートがあればそれに従う
3. 「ラベル」に従って、付けるラベルを決める

## 形式

- タイトル: コミットと同じ `<type>: <summary>`。50字前後
- 本文の見出し:
  - 概要（何を解決したか）
  - 変更点
  - 確認したこと（実行した検証と結果だけ。実行していない検証は書かない。未確認の点は明記する）
  - 関連 Issue（`Closes #n` / `Refs #n`、あるときだけ）
- 見出しも本文も、AGENTS.md の指定する言語で書く
- 設計の意図や注意点は、差分から読み取れないものだけ足す
- `gh pr create` には `--body-file` で本文を渡す

## ラベル

PR を作る前に、送り先のリポジトリでの権限を `gh repo view <owner>/<repo> --json viewerPermission` で確かめる（fork から送るときは fork ではなく送り先を見る）。

- `ADMIN` / `MAINTAIN` / `WRITE` / `TRIAGE`: `gh label list --repo <owner>/<repo> --limit 200` にある既存のラベルから内容に合うものを選び、`gh pr create --label` で付ける。新しいラベルは作らない。合うものがなければ付けない
- それ以外（`READ` や権限なし。主に外部のリポジトリ）: 付けない。CONTRIBUTING.md や PR テンプレートがラベルを指定していれば、本文で案を出すだけにする。triage 以上の権限がないと付けられず、付けてよいかも分からないため
