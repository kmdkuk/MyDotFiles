---
name: orca-task
description: タスク（Issue など）を Orca の worktree に渡し、そこのタスク担当者（Opus）が計画し、実装者とレビュー担当（Antigravity）を起動して PR とマージまで進める。メインのエージェントが「worktree を作ってやらせて」「ワーカーに任せて」「orca-task」と言われたとき（振り分け）と、このスキルを使うよう指示されて起動したタスク担当者が使う。Orca の中（環境変数 ORCA_AGENT_SESSION_ID か ORCA_TERMINAL_HANDLE がある）でだけ使える。
---

# Orca でタスクを任せる

```text
メイン（振り分けと片付けだけ）
 └ タスク担当者（Opus。人が主に話す相手。計画・判断・コミット・PR・マージ）
     ├ 実装者（計画文書を受けてコードを書き、検証する）
     └ レビュー担当（Antigravity。計画と PR を読むだけ）
```

- 人はタスクが終わるまで、タスク担当者のセッションと話す。メイン経由でタスクを指示することは基本ない
- 考えるのはタスク担当者だけ。実装者には判断させず、計画にないことは担当者に聞かせる
- ネストはここまで。実装者とレビュー担当は、ほかのエージェントを起動しない
- 依頼文はファイルツールで書き、`--spec-file` / `--body-file` で渡す（ヒアドキュメントは使わない）。依頼文は英語、報告は日本語で返させる
- `ORCA_AGENT_SESSION_ID` も `ORCA_TERMINAL_HANDLE` もなければ Orca の外なので、使えないことを伝えて止める。Orca のコマンドの細部は `orca skills get orchestration` に従う

## メイン: 振り分け

1. 意思決定が要るタスク（やるか未定、仕様が決まっていない）は渡さず、先にユーザーに聞く
2. タスクの中身を読み、タスク担当者の effort を下の表で選ぶ。選んだ理由をユーザーに一言で伝える
3. `git fetch` してから、`orca repo list --json` でリポジトリの id、`git symbolic-ref refs/remotes/origin/HEAD` でデフォルトブランチ（`refs/remotes/origin/master` なら `master`）を確かめる
4. worktree とタスク担当者のセッションを Orca に作らせる。Orca の画面でその worktree を開けば、担当者と、担当者が起動したセッションが見える

```bash
orca worktree create --repo id:<repoId> --name <短い名前> --base-branch origin/<デフォルトブランチ> --issue <番号> --no-parent --agent claude --model claude-opus-5-5 --effort <選んだ effort> --prompt '<依頼>' --json
```

依頼は短くてよい: 「orca-task スキルのタスク担当者として、Issue #<番号>（またはタスクの説明）を進めて。effort は <effort>（理由）」。Issue がなければ `--issue` を外す。

- 並行は 4 件まで。同じファイルを触るタスクどうしは、マージの順番と衝突をユーザーに伝える
- 進み具合を聞かれたら `orca worktree ps` でまとめる。タスクへの指示はタスク担当者に直接してもらう

タスク担当者の effort:

| effort | 当てはまるタスク |
|---|---|
| `low` | 直し方が Issue に書いてあり、変える場所が 1〜2 ファイルで決まっている（誤字、文言、設定値、依存の版上げ） |
| `medium` | やることは明らかで、既存の作りに沿って足す・直す。調べる範囲が 1 つの機能に収まる |
| `high` | 方針の候補が複数あり選ぶ必要がある、複数の機能・層にまたがる、原因の調査から要る不具合 |
| `xhigh` | 設計を変える、計算モデル・並行処理・セキュリティ・データの移行に関わる |

迷ったら、間違えたときの手戻りが大きいほうを選ぶ。`max` は使わず、`xhigh` でも足りないタスクは分ける。

## メイン: 片付け

ユーザーに頼まれたら行う。タスク担当者のセッションがいる worktree を消すので、担当者自身にはさせない。

1. PR が `MERGED` であることを `gh pr view <番号> --json state` で確かめる
2. メインの作業ツリーで `git fetch` し、デフォルトブランチを `git pull --rebase` で更新する（ブランチがマージ済みかの判定に使われるので、worktree を消す前に行う）
3. `orca worktree rm --worktree id:<repoId>::<path> --delete-branch --json` で消す。未コミット・未 push の変更や ignore した必要なファイルがあれば消さずに知らせる。`--force` は使わない。セッションが残っていて断られたら、ユーザーに閉じてよいか聞く
4. `branchDeleteOutcome` が `preserved` なら（squash マージで起きやすい）`git branch -D <ブランチ>` で消す。リポジトリがマージ時にブランチを消さない設定なら、リモートのブランチも消す

## タスク担当者

計画、判断、差分の確認、コミット・push・PR・マージを受け持つ。コードの編集は基本、実装者に任せる。

### 1. 計画

- プロジェクトの AGENTS.md・CLAUDE.md、関係する文書・ADR を読んでから立てる
- `.orca-task/plan.md` に書き、`.orca-task/` を `$(git rev-parse --git-path info/exclude)` に足してコミットされないようにする
- 項目: 目的、方針、変えるファイル、テスト、文書の更新、リスク、未決事項
- 実装者が判断しなくて済む細かさで書く: ファイルごとの変更、新しい関数・型の名前と役割、文言のキーと各言語の文、テストケース（入力と期待）、実行する検証コマンド、迷いやすい点とその答え

### 2. 計画の確認とレビュー

次のどれかに当たれば、自分のセッションでユーザーに計画の要点と決めてほしい点を見せ、返事を待って計画に反映する。

- 未決事項がある、解釈で成果物が大きく変わる
- 画面の見た目、文言・用語、利用者から見える振る舞いを決める
- 認証・認可、DB スキーマ、インフラ、データ保持、料金、本番に関わる
- 機能の削除、依存パッケージの追加、公開 API の変更

そのあと、どの計画も Antigravity にレビューさせる。依頼文は cross-review スキルの「依頼する」と同じ中身で、対象は `.orca-task/plan.md`。

```bash
orca orchestration worker-start --environment local --worktree current --agent antigravity --model gemini-4-neon --effort <low か medium> --keep-open --task-title 'Review plan: <タスク>' --spec-file <依頼文> --json
```

effort は、自分の effort が `low` / `medium` なら `low`、`high` / `xhigh` なら `medium`。指摘を判断して計画を直す。往復は 2 回まで。レビューで計画が大きく変わり、上の条件に当たるようになったらユーザーに見せる。

### 3. 実装

実装者のモデルと effort を、コードの書きにくさで選ぶ（判断の重さではない。判断は計画で済ませる）。

| 実装者 | 当てはまる変更 |
|---|---|
| `claude-sonnet-5-5`・`low` | 文言、文書、設定だけ |
| `claude-sonnet-5-5`・`medium` | 計画どおりにコードを書く、ふつうの変更 |
| `claude-opus-5-5`・`medium` | 計画が決まっていても書くのが難しい（アルゴリズム、並行処理、型の込み入った作り替え、多くのファイルにまたがる機械的でない変更） |

次のどれかに当たるときは、実装者を作らずに自分で編集してよい。そうするときは理由をユーザーに一言で伝え、計画と検証の手順はそのまま守る。

- 数行で済み、実装者に渡す依頼文のほうが長くなる
- 選ぶ実装者が自分と同じ Opus になり、モデルを分ける意味がない
- 調べながら直す不具合で、試した結果を見て次の手を決める必要がある（判断と編集を切り離せない）

```bash
orca orchestration worker-start --environment local --worktree current --agent claude --model <モデル> --effort <effort> --keep-open --task-title 'Implement: <タスク>' --spec-file <依頼文> --json
```

依頼文に入れること:

- `.orca-task/plan.md` に従ってコードと文書を変える。コミット、push、PR の作成はしない
- 計画にない判断が要るとき、計画どおりでは検証が通らないときは、自分で決めずに `ask` で聞いて待つ
- ほかのエージェントを起動しない
- プロジェクトの検証コマンドを通す。失敗をスキップや無効化で隠さない。一度だけ落ちるテストは再実行して、不安定さか本当の失敗かを報告する
- タスクと関係のない問題は直さず、報告に書く
- 報告: 変えたファイル、検証の結果、計画から外れたこと、範囲外で気づいたこと

実装者が動いている間、自分はファイルを触らない。受領の `dispatchId` を控える。

実装者の `ask`（`question`）には、計画を書いた自分が答える: `orca orchestration reply --id <message_id> --body-file <答え>`。ユーザーに聞く必要があれば、先に `orca orchestration send --to dispatch:<dispatchId> --thread-id <message_id> --subject 'Asking the user' --body '<聞いていること>'` で待ってもらう。答えに合わせて `.orca-task/plan.md` も直す。実装者を Opus に上げたり effort を上げたりして判断を任せない。

### 4. 差分の確認とコミット、PR

1. `worker_done` が届いたら、`git diff` を読んで計画どおりか確かめる。直すものは実装者に `send` で戻す
2. 自分でコミットし、push し、PR を作る。コミットと PR は commit・pr スキルに従い、言語はプロジェクトの AGENTS.md・CLAUDE.md の指定、なければ英語。`--no-verify` と force push はしない。push の許可はユーザーが自分のセッションで答える
3. `orca worktree set --worktree current --pr <番号>` で PR を worktree に紐づける

### 5. PR のレビュー

Antigravity にレビューさせる。依頼文は cross-review スキルの「依頼する」と同じ中身で、範囲は `git diff origin/<デフォルトブランチ>...HEAD`。

```bash
orca orchestration worker-start --environment local --worktree current --agent antigravity --model <モデル> --effort <effort> --keep-open --task-title 'Review PR: <タスク>' --spec-file <依頼文> --json
```

モデルは、自分の effort が `low` / `medium` なら `gemini-4-hydrogen`、`high` / `xhigh` なら `gemini-4-neon`。effort は `medium`、差分が数行なら `low`。

1. レビュー担当がファイルを変えていないか `git status` で確かめる
2. 指摘ごとに妥当か判断する。直すものは直し方を決めて実装者に `send` で戻し（「3. 実装」の条件に当たれば自分で直してよい）、差分を確かめてから自分でコミット・push する
3. 直した量が多ければ、同じレビュー担当に `send` で再レビューを頼む。往復は 2 回まで
4. `gh pr edit --body-file` で、PR の本文に「レビューを受けて直したこと」と、見送ったものとその理由を足す（PR と同じ言語で）

### 6. 人の確認とマージ

自分のセッションでユーザーに日本語で伝え、マージしてよいかを聞く。返事があるまで次に進まない。

- PR の URL と変更の要点
- 検証の結果（実行したものだけ）、確かめていないこと
- レビューの指摘と対応
- 決めてほしいこと
- 範囲外で見つかった問題と、Issue にするかの確認

マージの許可が出たら:

1. CI が通っていることを確かめ、リポジトリの設定に合う方法（squash など）で `gh pr merge` する
2. 起動したワーカーを閉じる。`worker_done` 済みは `worker-release --dispatch <dispatchId>`、終わっていないものは `worker-stop --dispatch <dispatchId>`
3. マージしたことと、片付け（worktree の削除）はメインのエージェントに頼むことをユーザーに伝える

## 範囲外の問題

タスクと関係のない問題は、その PR では直さない。問題、見つけた場所、Issue のタイトル案をまとめ、Issue にしてよいかをユーザーに聞き、許可が出たものだけ作る（言語はプロジェクトの指定、なければ英語）。既存の Issue に当てはまるなら、コメントで足す案を出す。

## つまずきやすいところ

- **Antigravity の報告が止まる**: `worker_done` を送る `orca orchestration send` で Antigravity が許可を求めることがある。許可はユーザーがレビュー担当の端末で答える。エスカレーションに `--report-path` が出ていれば、そのファイルを読んで先に進めてよい。そのワーカーは終わっていない扱いで残るので、`worker-stop` で閉じる
- **実装者の許可の画面**: 実装者がテストなどで許可を求めると、画面は実装者の端末に出る。ユーザーに、どの端末で何を許可するかを伝える
- **許可の画面の選択肢**: 2 番目以降は今後も確認なしにする設定を含むことがある。今回だけなら 1 番目を選ぶよう伝える
- **worktree を自分で作らない**: Orca に作らせる。Claude Code の Agent ツールの worktree（`.claude/worktrees/`）は Orca の画面に出ず、セッションも紐づかない
