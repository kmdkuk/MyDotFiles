---
name: cross-review
description: 実装した変更を、Orca で別のエージェント（Claude なら Antigravity、Antigravity なら Claude）にレビューさせ、指摘を判断して反映する。「別のエージェントにレビューさせて」「Antigravity にレビューさせて」「cross-review」と言われたときに使う。Orca の中（環境変数 ORCA_AGENT_SESSION_ID か ORCA_TERMINAL_HANDLE がある）でだけ使える。
---

# クロスレビュー

実装は自分、レビューは別のエージェントが行う。レビュー担当は同じ worktree で読むだけにし、編集は自分だけが行う。

## 準備

- `ORCA_AGENT_SESSION_ID` も `ORCA_TERMINAL_HANDLE` もなければ Orca の外なので、使えないことを伝えて止める
- 変更は、プロジェクトの検証コマンド（`make test` など）が通った状態にしておく。コミットは任意
- レビュー担当: 指定がなければ、自分が Claude なら `antigravity`、それ以外なら `claude`。`orca agent installed --json` にあるか確かめる
- worktree の指定: 自分のチャットがその worktree にあれば `current`。別の worktree で作業しているときは `orca worktree list --json` の `id` を使い `id:<repoId>::<path>` で渡す

## 依頼する

依頼文をファイルに書く（ヒアドキュメントは使わない）。英語で、次を入れる。

- 編集・コミット・push をしないこと。指摘だけ返すこと
- 背景（Issue や目的）と、変更の要約
- 範囲: `origin/<デフォルトブランチ>` との差分と未コミットの変更。通った検証コマンド
- 特に見てほしい点
- 指摘ごとに file:line、問題の理由、直し方を書くこと。問題がなければそう明記すること

```bash
orca orchestration worker-start --environment local --spec-file <依頼文> --worktree <worktree> --agent <レビュー担当> --json
```

失敗したら再実行せず、出力の指示に従う。成功したら `dispatchId` を控えてターンを終える。レビュー担当が終わると Orca が `worker_done` のメールで起こす。

## 結果を受けたら

1. `git status` と `git diff` で、レビュー担当がファイルを変えていないか確かめる。変わっていたら直す前に報告する
2. 指摘ごとに妥当か判断する。妥当なものだけ直し、見送るものは理由を残す
3. 直したら検証コマンドをもう一度通す
4. 直した量が多ければ、同じレビュー担当に再レビューを頼む。往復は2回までにする

   ```bash
   orca orchestration send --to dispatch:<dispatchId> --subject '<件名>' --body-file <依頼文>
   ```

5. PR があれば、`gh pr edit --body-file` で本文に直したことと、見送ったものとその理由を足す（引き継いだ担当者が確かめられるように）

## 報告

ユーザーに日本語で、指摘の一覧、直したもの、見送ったものと理由、検証結果を短く伝える。コミット・push・PR 作成は頼まれたときだけ行う。
