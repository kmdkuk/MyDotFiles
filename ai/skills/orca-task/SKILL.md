---
name: orca-task
description: タスク（Issue など）を Orca の worktree とワーカーに任せ、計画 → 計画のレビュー → 実装 → PR → Antigravity のレビュー → 人の確認 → マージと片付けまで進める。「worktree を作ってやらせて」「ワーカーに任せて」「orca-task」と言われたとき、複数のタスクを並行で進めるときに使う。Orca の中（環境変数 ORCA_AGENT_SESSION_ID か ORCA_TERMINAL_HANDLE がある）でだけ使える。
---

# Orca でタスクを任せる

自分（メインのエージェント）は進行役になる。コードは書かず、ワーカーへの依頼、結果の判断、ユーザーへの報告を受け持つ。モデルを選んだ意味がなくなるので、修正もワーカーに戻す。

## 準備

- `ORCA_AGENT_SESSION_ID`（Claude のチャット）も `ORCA_TERMINAL_HANDLE`（Antigravity などの端末）もなければ Orca の外なので、使えないことを伝えて止める
- `orca skills get orchestration` で Orca の手引きを読み込む。コマンドの細部はそちらに従う
- `git fetch` してから、`orca repo list --json` でリポジトリの id、`git symbolic-ref refs/remotes/origin/HEAD` でデフォルトブランチを確かめる（`refs/remotes/origin/master` なら `master`）
- 依頼文はファイルツールで書き、`--spec-file` / `--body-file` で渡す（ヒアドキュメントは使わない）。依頼文は英語、報告は日本語で返させる
- 並行は 4 件まで。同じファイルを触るタスクどうしは、マージの順番と衝突をユーザーに伝える
- 意思決定が要るタスク（やるか未定、仕様が決まっていない）は任せず、先にユーザーに聞く

## モデルと effort

考えるのは計画だけにする。計画で判断を出し切り、実装は計画を書き写すだけの作業にして軽いモデルに任せる。

モデルは段階で決まる。effort は既定を置かず、起動する前に進行役がタスクの中身を読んで段階ごとに選ぶ。選んだ effort と理由は、起動するときにユーザーへ一言で伝える。

| 段階 | agent・model | effort の選び方 |
|---|---|---|
| 計画 | `claude`・`claude-opus-5-5` | 下の表で選ぶ |
| 計画のレビュー | `antigravity`・`gemini-4-neon` | 計画の effort が `low` / `medium` なら `low`、`high` / `xhigh` なら `medium` |
| 実装・修正 | `claude`・`claude-sonnet-5-5` | 判断は計画で済んでいるので `low` が基本。変えるファイルが 5 を超える、または複数のモジュールにまたがるときは `medium` |
| PR のレビュー | `antigravity`・計画の effort が `low` / `medium` なら `gemini-4-hydrogen`、`high` / `xhigh` なら `gemini-4-neon` | `medium`。差分が数行なら `low` |

ここで「計画の effort」は、進行役が計画のワーカーに付けた effort を指す。計画が見積もった難しさのほうが高ければ、そちらに上げて後の段階を選ぶ。

計画の effort:

| effort | 当てはまるタスク |
|---|---|
| `low` | 直し方が Issue に書いてある、変える場所が 1〜2 ファイルで決まっている（誤字、文言、設定値、依存の版上げ） |
| `medium` | やることは明らかで、既存の作りに沿って足す・直す。調べる範囲が 1 つの機能に収まる |
| `high` | 方針の候補が複数あり選ぶ必要がある、複数の機能・層にまたがる、原因の調査から要る不具合 |
| `xhigh` | 設計を変える、計算モデル・並行処理・セキュリティ・データの移行に関わる、`high` で立てた計画がレビューで大きく崩れた |

- 迷ったら、間違えたときの手戻りの大きさで決める。手戻りが大きいほうを高くする
- 実装のワーカーには判断させない。計画にない判断が要ると分かったら、実装は止めて計画に戻す（「3. 実装と PR」）。実装を Opus に上げたり effort を上げたりして済ませない
- `max` は使わない。`xhigh` でも足りないタスクは分ける
- モデル名と effort の値は `orca agent models --agent <id> --json` で今あるものを確かめる

## 1. 計画

```bash
orca orchestration worker-start --environment local --worktree new-top-level --repo id:<repoId> --name <短い名前> --base-branch origin/<デフォルトブランチ> --agent claude --model claude-opus-5-5 --effort <選んだ effort> --keep-open --task-title 'Plan: <タスク>' --spec-file <依頼文> --json
```

worktree は Orca に作らせ、すべてのワーカーをその worktree で `--keep-open` 付きで起動する。こうすると、Orca の画面でその worktree を開けば、タスクを進めている Claude と Antigravity のセッションが並んで見える。

起動したら、受領（`worker-start --json` の出力）から `workspace` と `dispatchId` を控える。以後、同じ worktree は `--worktree id:<workspace>`、ワーカーへの `send`・`worker-stop`・`worker-release` は `dispatchId` で指す。控え忘れたら `orca orchestration worker-list --environment local` や `worker-show --dispatch <dispatchId> --json` で確かめる。Issue があれば、すぐに `orca worktree set --worktree id:<workspace> --issue <番号>` で紐づける。

依頼文に入れること:

- コードは変えず、計画だけを作る。`.orca-task/plan.md` に書き、`.orca-task/` を `$(git rev-parse --git-path info/exclude)` に足してコミットされないようにする
- 計画の項目: 目的、方針、変えるファイル、テスト、文書の更新、リスク、未決事項（人が決めること）、難しさ（`low` / `medium` / `high` / `xhigh` と理由）
- 実装する人が判断しなくて済む細かさで書く: ファイルごとの変更、新しい関数・型の名前と役割、文言のキーと日英の文、テストケース（入力と期待）、実行する検証コマンド、迷いやすい点とその答え
- プロジェクトの AGENTS.md・CLAUDE.md と、関係する文書・ADR を読んでから立てる

## 2. 計画のレビュー

計画は必ず Antigravity にレビューさせる。そのうえで、次のどれかに当たる計画は、レビューの前にユーザーにも見せる。

- 未決事項がある、解釈で成果物が大きく変わる
- 画面の見た目、文言・用語、利用者から見える振る舞いを決める
- 認証・認可、DB スキーマ、インフラ、データ保持、料金、本番に関わる
- 機能の削除、依存パッケージの追加、公開 API の変更

ユーザーに見せるときは、計画の要点と決めてほしい点を日本語で短く書き、返事を待つ。返事が来たら計画のワーカーに `send` で反映させ、直った計画を Antigravity のレビューに回す。

Antigravity のレビューは、cross-review スキルと同じ形で頼む（読むだけ、編集・コミットしない、指摘ごとに file:line と理由と直し方、問題がなければそう書く）。対象は `.orca-task/plan.md` とする。

```bash
orca orchestration worker-start --environment local --worktree id:<workspace> --agent antigravity --model gemini-4-neon --effort <選んだ effort> --keep-open --task-title 'Review plan: <タスク>' --spec-file <依頼文> --json
```

指摘を判断し、直すものは計画のワーカーに `send` で戻す。往復は 2 回まで。レビューで計画が大きく変わり、上の条件に当たるようになったら、実装の前にユーザーに見せる。

## 3. 実装と PR

```bash
orca orchestration worker-start --environment local --worktree id:<workspace> --agent claude --model claude-sonnet-5-5 --effort <選んだ effort> --keep-open --task-title 'Implement: <タスク>' --spec-file <依頼文> --json
```

依頼文に入れること:

- `.orca-task/plan.md` に従う。計画にない判断が要るとき、計画どおりでは検証が通らないときは、自分で決めずに `ask` で聞いて待つ
- プロジェクトの検証コマンドを通す。失敗をスキップや無効化で隠さない。一度だけ落ちるテストは再実行して、不安定さか本当の失敗かを報告する
- 文書の更新、コミット、push、PR の作成まで行う。コミットと PR は commit・pr スキルに従い、言語はプロジェクトの AGENTS.md・CLAUDE.md の指定、なければ英語にする。`--no-verify` と force push はしない
- タスクと関係のない問題を見つけても直さず、Issue も作らない。報告に書く
- 報告: PR の URL、変更点、検証の結果、計画から外れたこと、範囲外で気づいたこと

PR ができたら `orca worktree set --worktree id:<workspace> --pr <番号>` で紐づける。

実装のワーカーから `ask`（`question`）が届いたら:

1. 自分では答えない。`orca orchestration send --to dispatch:<実装の dispatchId> --thread-id <message_id> --subject 'Checking with the planner' --body '<確かめていること>'` で待ってもらう
2. 計画のワーカーに `send` で判断と `.orca-task/plan.md` の更新を頼む。人が決めることならユーザーに聞く
3. 決まったら `orca orchestration reply --id <message_id> --body-file <答え>` で実装のワーカーに返す

## 4. PR のレビュー

依頼文は cross-review スキルの「依頼する」と同じ中身で書く。範囲は `git diff origin/<デフォルトブランチ>...HEAD`。起動は cross-review の例ではなく、次の形にする（モデルと effort は「モデルと effort」の表）。

```bash
orca orchestration worker-start --environment local --worktree id:<workspace> --agent antigravity --model <選んだモデル> --effort <選んだ effort> --keep-open --task-title 'Review PR: <タスク>' --spec-file <依頼文> --json
```


1. レビュー担当がファイルを変えていないか `git status` で確かめる
2. 指摘ごとに妥当か判断する。直し方が決まっているものは実装のワーカーに `send` で戻し、修正、検証、コミット、push まで任せる。設計の判断が要るものは、先に計画のワーカーに直し方を決めさせる
3. 見送るものは理由を残す。別の Issue が要るものは「範囲外の問題」の扱いに従う
4. 直した量が多ければ、同じレビュー担当に `send` で再レビューを頼む。往復は 2 回まで
5. 進行役が `gh pr edit --body-file` で、PR の本文に「レビューを受けて直したこと」と、見送ったものとその理由を足す（PR と同じ言語で）

## 5. 人の確認

ユーザーに日本語で次を伝え、マージしてよいかを聞く。返事があるまで次に進まない。

- PR の URL と変更の要点
- 検証の結果（実行したものだけ）、確かめていないこと
- レビューの指摘と対応
- 決めてほしいこと、マージの順番の注意
- 範囲外で見つかった問題と、Issue にするかの確認

## 範囲外の問題

ワーカーやレビュー担当が、タスクと関係のない問題を見つけたときの扱い。

- その PR では直さない
- 問題、見つけた場所、Issue のタイトル案をまとめ、Issue にしてよいかをユーザーに聞く。許可が出たものだけ作る（言語はプロジェクトの指定、なければ英語）
- 既存の Issue に当てはまるなら、新しく作る代わりにコメントで足す案を出す

## 6. マージと片付け

マージの許可が出たものだけ行う。

1. CI が通っていることを確かめ、リポジトリの設定に合う方法（squash など）で `gh pr merge` する
2. メインの作業ツリーで `git fetch` し、デフォルトブランチを `git pull --rebase` で更新する（worktree を消す前に行う。ブランチがマージ済みかの判定に使われる）
3. `--keep-open` で残したワーカーを閉じる。終わったもの（`worker_done` 済み）は `worker-release --dispatch <dispatchId>`、終わっていないものは `worker-stop --dispatch <dispatchId>`
4. `orca worktree rm --worktree id:<workspace> --delete-branch --json` で worktree を消す。未コミット・未 push の変更や ignore した必要なファイルがあれば消さずに知らせる。`--force` は使わない
5. 結果の `branchDeleteOutcome` が `preserved` なら（squash マージだと起きやすい）、`gh pr view <番号> --json state` が `MERGED` であることを確かめてから `git branch -D <ブランチ>` で消す
6. リポジトリがマージ時にブランチを消さない設定なら、リモートのブランチも消す

## つまずきやすいところ

- **Antigravity の報告が止まる**: `worker_done` を送る `orca orchestration send` で Antigravity が許可を求めることがある。エスカレーションに `--report-path` が出ていれば、そのファイルを読んで先に進めてよい。そのワーカーは終わっていない扱いのまま残るので、片付けでは `worker-stop` で閉じる。許可はユーザーがワーカーの端末で答える（Antigravity の設定で `orca` を許可しておくと止まらない）
- **push で止まる**: プロジェクトの設定で `git push` が確認対象だと、ワーカーが止まる。自分が代わりに許可しない。push の中身（ブランチ、force でないこと、変更の要点）を確かめてユーザーに伝え、ワーカーの端末で答えてもらう
- **許可の画面の選択肢**: 2 番目以降は今後も確認なしにする設定を含むことがある。今回だけなら 1 番目を選ぶよう伝える
- **worktree を自分で作らない**: 最初のワーカーの `--worktree new-top-level` に作らせる。Claude Code の Agent ツールの worktree（`.claude/worktrees/`）は Orca の画面に出ず、セッションも紐づかないので使わない
