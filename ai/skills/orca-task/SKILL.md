---
name: orca-task
description: タスク（Issue など）を Orca の worktree に渡し、そこのタスク担当者（Opus）が計画し、実装者とレビュー担当（Antigravity）を起動して PR、マージ、片付けまで進める。メインのエージェントが「worktree を作ってやらせて」「ワーカーに任せて」「orca-task」と言われたとき（振り分け）と、このスキルを使うよう指示されて起動したタスク担当者が使う。「orca-task を見直して」と言われたときは、たまった振り返りからスキルを直す。Orca の中（環境変数 ORCA_AGENT_SESSION_ID か ORCA_TERMINAL_HANDLE がある）でだけ使える。
---

# Orca でタスクを任せる

```text
メイン（振り分けだけ）
 └ タスク担当者（Opus。人が主に話す相手。計画・判断・コミット・PR・マージ・片付け）
     ├ 実装者（計画文書を受けてコードを書き、検証する）
     └ レビュー担当（Antigravity。計画と PR を読むだけ）
```

- 人はタスクが終わるまで、タスク担当者のセッションと話す。メイン経由でタスクを指示することは基本ない
- 考えるのはタスク担当者だけ。実装者には判断させず、計画にないことは担当者に聞かせる
- ネストはここまで。実装者とレビュー担当は、ほかのエージェントを起動しない
- `ORCA_AGENT_SESSION_ID` も `ORCA_TERMINAL_HANDLE` もなければ Orca の外なので、使えないことを伝えて止める

## メイン: 振り分け

1. 意思決定が要るタスク（やるか未定、仕様が決まっていない）は渡さず、先にユーザーに聞く
2. Issue とユーザーの依頼文だけを読み、タスク担当者の effort を下の表で選ぶ。コードは読まない（調べるのは担当者の仕事で、二重になる）。選んだ理由をユーザーに一言で伝える
3. `git fetch` してから、`orca repo list --json` でリポジトリの id、`git symbolic-ref refs/remotes/origin/HEAD` でデフォルトブランチ（`refs/remotes/origin/master` なら `master`）を確かめる
4. worktree とタスク担当者のセッションを Orca に作らせる。担当者は `--surface chat` でチャットとして起動する（Orca の設定が CLI だと端末になり、読みにくく、`orca agent send` も届かない）。Orca の画面でその worktree を開けば、担当者と、担当者が起動したセッションが見える

```bash
orca worktree create --repo id:<repoId> --name <短い名前> --base-branch origin/<デフォルトブランチ> --issue <番号> --no-parent --agent claude --surface chat --model claude-opus-5-5 --effort <選んだ effort> --prompt '<依頼>' --json
```

作成の結果は `--json` の出力全体（`ok` と `result.worktree.path`）で確かめる。失敗に見えても再実行しない（同じ名前の worktree と担当者が二重にでき、名前に `-2` が付く）。まず `orca worktree list --json` か `orca worktree ps` で、できているかを確かめる。

依頼は短くてよい: 「orca-task スキルのタスク担当者として、Issue #<番号>（またはタスクの説明）を進めて。effort は <effort>（理由）。デフォルトブランチは <名前>」。Issue がなければ `--issue` を外す。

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

## タスク担当者

計画、判断、差分の確認、コミット・push・PR・マージ・片付けを受け持つ。コードの編集は基本、実装者に任せる。

- 最初に `orca skills get orchestration` で Orca の手引きを読み込む。コマンドの細部はそちらに従う
- ワーカーへの依頼文は英語でファイルツールで書き、`.orca-task/`（コミットされない）に置いて `--spec-file` / `--body-file` で渡す（ヒアドキュメントは使わない）。報告は日本語で返させる
- `worker-start` で起動したワーカーは、受領の `dispatchId` を役割と一緒に控える（再依頼、`reply`、片付けで使う）
- ワーカーが終わるたびに `git status` で、頼んでいないファイルの変更がないか確かめる
- レビュー担当は、結果を受け取って再レビューが要らないと決めたら `orca orchestration worker-release --dispatch <dispatchId>` で閉じてよい。実装者はレビューの指摘を戻すために、マージまで開いておく
- 各ターンは全文脈を読み直すので、確認のコマンドは 1 回の呼び出しにまとめる（例: `git status --short && git diff --stat && git log --oneline origin/<デフォルトブランチ>..HEAD`）

### 1. 計画

- プロジェクトの AGENTS.md・CLAUDE.md、関係する文書・ADR を読んでから立てる
- `.orca-task/plan.md` に書き、`.orca-task/` を `$(git rev-parse --git-path info/exclude)` に足してコミットされないようにする
- 項目: 目的、方針、変えるファイル、テスト、文書の更新、リスク、未決事項
- 書き始める前に、自分で編集するか実装者に任せるかを「3. 実装」の条件で決め、計画に書く
- 実装者に渡すなら、判断しなくて済む細かさで書く: ファイルごとの変更、新しい関数・型の名前と役割、文言のキーと各言語の文、テストケース（入力と期待）、実行する検証コマンド、迷いやすい点とその答え。自分で編集するなら（「3. 実装」）要点だけでよい

### 2. 計画の確認とレビュー

次のどれかに当たれば、自分のセッションでユーザーに計画の要点と決めてほしい点を見せ、返事を待って計画に反映する。

- 未決事項がある、解釈で成果物が大きく変わる
- 画面の見た目、文言・用語、利用者から見える振る舞いを決める
- 認証・認可、DB スキーマ、インフラ、データ保持、料金、本番に関わる
- 機能の削除、依存パッケージの追加、公開 API の変更

自分の effort が `medium` 以上なら、Antigravity に計画をレビューさせる（`low` は省く。差分が小さく、PR のレビューで足りる）。依頼文は cross-review スキルの「依頼する」と同じ中身で、対象は `.orca-task/plan.md`。effort は、自分が `medium` なら `low`、`high` / `xhigh` なら `medium`。

```bash
orca orchestration worker-start --environment local --worktree current --agent antigravity --model gemini-4-neon --effort <effort> --keep-open --task-title 'Review plan: <タスク>' --spec-file <依頼文> --json
```

指摘を判断して計画を直す。再レビューは、方針が大きく変わったときだけ 1 回。レビューで計画が大きく変わり、上の条件に当たるようになったらユーザーに見せる。

### 3. 実装

次のどれかに当たるときは、実装者を作らずに自分で編集する。そうするときは理由をユーザーに一言で伝え、検証の手順は守る。

- 小さいタスク: 自分の effort が `low` / `medium` で、変更が 3 ファイル・合わせて 50 行ほどに収まる見込み。実装者に任せると、細かい計画を書く手間と、実装者がコードを読み直す手間（数万トークン）のほうが、Sonnet で書いて浮く分より重くなる
- 自分の effort が `low` / `medium` で、書くのが難しく Opus の実装者が要る（同じモデルを分ける意味がない）
- 調べながら直す不具合で、試した結果を見て次の手を決める必要がある（判断と編集を切り離せない）

それ以外は実装者を起動する。モデルと effort は、判断の重さではなくコードの書きにくさで選ぶ（判断は計画で済ませる）。

| 実装者 | 当てはまる変更 |
|---|---|
| `claude-sonnet-5-5`・`low` | 文言、文書、設定だけ |
| `claude-sonnet-5-5`・`medium` | 計画どおりにコードを書く、ふつうの変更 |
| `claude-opus-5-5`・`medium` | 自分の effort が `high` / `xhigh` で、計画が決まっていても書くのが難しい（アルゴリズム、並行処理、型の込み入った作り替え）。長い履歴を持つ自分より、新しい文脈の `medium` に書かせるほうが安い |

```bash
orca orchestration worker-start --environment local --worktree current --agent claude --model <モデル> --effort <effort> --keep-open --task-title 'Implement: <タスク>' --spec-file <依頼文> --json
```

依頼文に入れること:

- `.orca-task/plan.md` に従ってコードと文書を変える。コミット、push、PR の作成はしない
- 計画にない判断が要るとき、計画どおりでは検証が通らないときは、自分で決めずに `ask` で聞いて待つ
- ほかのエージェントを起動しない
- プロジェクトの検証コマンドを通す。一度だけ落ちるテストは再実行して、不安定さか本当の失敗かを報告する
- タスクと関係のない問題は直さず、報告に書く
- 報告: 変えたファイル、検証の結果、計画から外れたこと、範囲外で気づいたこと

実装者が動いている間、自分はファイルを触らない。

実装者の `ask`（`question`）には、計画を書いた自分が答える: `orca orchestration reply --id <message_id> --body-file <答え>`。ユーザーに聞く必要があれば、先に `orca orchestration send --to dispatch:<dispatchId> --thread-id <message_id> --subject 'Asking the user' --body '<聞いていること>'` で待ってもらう。答えに合わせて `.orca-task/plan.md` も直す。実装者のモデルや effort を上げて判断を任せない。

### 4. 差分の確認とコミット、PR

1. 実装者の `worker_done` が届いたら（自分で編集したときは検証が通ったら）、`git diff --stat` と、計画の中心になる箇所の差分を読んで計画どおりか確かめる。行単位の細かい確認は PR のレビューに任せる。直すものは実装者に `send` で戻す
2. 自分でコミットし、push し、PR を作る。コミットと PR は commit・pr スキルに従う。push の許可はユーザーが自分のセッションで答える
3. `orca worktree set --worktree current --pr <番号>` で PR を worktree に紐づける

### 5. PR のレビュー

Antigravity にレビューさせる。依頼文は cross-review スキルの「依頼する」と同じ中身で、範囲は `git diff origin/<デフォルトブランチ>...HEAD`。モデルは、自分の effort が `low` / `medium` なら `gemini-4-hydrogen`、`high` / `xhigh` なら `gemini-4-neon`。effort は `medium`、差分が数行なら `low`。

```bash
orca orchestration worker-start --environment local --worktree current --agent antigravity --model <モデル> --effort <effort> --keep-open --task-title 'Review PR: <タスク>' --spec-file <依頼文> --json
```

1. 指摘ごとに妥当か判断する。直すものは直し方を決めて実装者に `send` で戻す（「3. 実装」の条件に当たれば自分で直す）
2. 直したら、変更が影響する検証をもう一度通す（画面や CSS に触れたら画面の検証も）。通さなかった検証は理由を報告に書く。差分を確かめてから自分でコミット・push する
3. 直した量が多ければ、同じレビュー担当に `send` で再レビューを頼む。往復は 2 回まで
4. `gh pr edit --body-file` で、PR の本文に「レビューを受けて直したこと」と、見送ったものとその理由を足す（PR と同じ言語で）

### 6. 人の確認、マージ、片付け

自分のセッションでユーザーに日本語で伝え、マージと片付けをしてよいかを 1 回で聞く。返事があるまで次に進まない。

- PR の URL と変更の要点
- 検証の結果（実行したものだけ）、確かめていないこと
- レビューの指摘と対応
- 決めてほしいこと
- 範囲外で見つかった問題と、Issue にするかの確認
- 片付けると、この worktree と自分のセッションが閉じること

許可が出たら:

1. デフォルトブランチが進んで衝突する、またはマージを待っていたほかの PR が入ったときは、`git fetch` して `git rebase origin/<デフォルトブランチ>` し、検証を通し直してから `git push --force-with-lease` する（自分の PR のブランチに限る。`--force` は使わない）。衝突の解き方に判断が要るときはユーザーに聞く
2. CI が通っていることを確かめ、リポジトリの設定に合う方法（squash など）で `gh pr merge` する（`--delete-branch` は付けない。worktree の中ではデフォルトブランチに切り替えられない）
3. まだ開いているワーカーを閉じる。`worker_done` 済みは `orca orchestration worker-release --dispatch <dispatchId>`、終わっていないものは `orca orchestration worker-stop --dispatch <dispatchId>`
4. 「振り返り」の節に従って振り返りを残す
5. ユーザーに、マージしたことと、これから片付けることを伝える（片付けると、この会話は続けられない）
6. `git status` で未コミットの変更や ignore した必要なファイルがないことを確かめる。あれば片付けずに知らせる
7. `git checkout --detach` してから `git branch -D <ブランチ>` でローカルのブランチを消す。リポジトリがマージ時にブランチを消さない設定なら `git push origin --delete <ブランチ>` も行う
8. `orca worktree rm --worktree id:<repoId>::<path> --json` で worktree を消す（`id` は `orca worktree current --json` で確かめる。`current` は指定できない）。Orca は中のセッションを自分も含めて止めてから消す。`--force` は使わない

ユーザーが「片付けは後で」と答えたら 7〜8 を行わない。あとでメインのエージェントか担当者に頼まれたら、同じ手順で片付ける。

### 振り返り

マージしたとき（タスクをやめたときも）、片付けの前に、スキルを直す材料を残す。スキルはここでは直さない。

- 置き場所: kmdkuk/MyDotFiles-private の Issue「orca-task の振り返り」にコメントで足す（なければ作る）。MyDotFiles は公開リポジトリなので、private なリポジトリの話を書かないよう、こちらに置く
- 書き方: 日本語で 3〜5 行。ほかの環境で読んでも分かるように、リポジトリ、Issue、PR を名前と番号で書く。番号は `` `kmdkuk/hasrange#82` `` のようにバッククォートで囲む（囲まないと、言及した Issue や PR すべてに、この Issue からの言及が表示される）。秘密情報は書かない
- 項目:
  - タスクと、選んだ effort・実装者（自分で書いたかどうか）
  - つまずいたこと、ユーザーが介入したこと、スキルと違う判断をした場面とその理由
  - トークンの量（分かる範囲で）: Claude の会話記録（`~/.claude/projects/` の下で、この worktree のパスに当たるディレクトリの `*.jsonl`）の `usage` から、担当者と実装者の呼び出し回数と、最後の文脈の大きさ。取れなければ省く
  - スキルを直す案があれば 1 行で

## メイン: スキルの見直し

ユーザーに「orca-task を見直して」と頼まれたときだけ行う。

1. kmdkuk/MyDotFiles-private の Issue「orca-task の振り返り」のコメントのうち、前回の見直しより後のものを読む
2. 2 回以上出てきた問題と、1 回でも手戻りが大きかった問題だけを拾う。1 回だけの小さな出来事では直さない
3. 直す案（問題、根拠になった振り返り、スキルの変更）をユーザーに見せ、承認されたものだけ MyDotFiles の PR にする。スキルが長くなるときは、消せる記述がないかも見る
4. Issue に「ここまで見直した」とコメントし、PR の番号（バッククォートで囲む）と、見送った案とその理由を書く

## 範囲外の問題

タスクと関係のない問題は、その PR では直さない。問題、見つけた場所、Issue のタイトル案をまとめ、Issue にしてよいかをユーザーに聞き、許可が出たものだけ作る。既存の Issue に当てはまるなら、コメントで足す案を出す。

## つまずきやすいところ

- **Plan Mode で始まる**: Claude Code が既定で Plan Mode の環境では、担当者は計画をまず Plan Mode の提案としてユーザーに見せることになる。これを「2. 計画の確認」とし、承認されてから `.orca-task/plan.md` を書いて先に進む
- **Antigravity の報告が止まる**: `worker_done` を送る `orca orchestration send` で Antigravity が許可を求めることがある。許可はユーザーがレビュー担当の端末で答える。エスカレーションに `--report-path` が出ていれば、そのファイルを読んで先に進めてよい。そのワーカーは終わっていない扱いで残るので、片付けでは `worker-stop` で閉じる
- **実装者の許可の画面**: 実装者がテストなどで許可を求めると、画面は実装者の端末に出る。ユーザーに、どの端末で何を許可するかを伝える
- **許可の画面の選択肢**: 2 番目以降は今後も確認なしにする設定を含むことがある。今回だけなら 1 番目を選ぶよう伝える
- **worktree の二重作成**: `orca worktree create` は失敗に見えても再実行しない。`grep` で出力の一部だけを見ると成功を見落としやすい。`orca worktree list --json` で確かめてから判断する。二重にできたら、作ったばかりの側を `orca worktree rm` で消す
- **worktree を自分で作らない**: Orca に作らせる。Claude Code の Agent ツールの worktree（`.claude/worktrees/`）は Orca の画面に出ず、セッションも紐づかない
