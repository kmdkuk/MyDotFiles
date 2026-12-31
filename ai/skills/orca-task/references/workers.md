# タスク担当者: ワーカーの起動と扱い

SKILL.md の「タスク担当者」の各段階で、ワーカーを起動・操作するときに読む。ここのコマンドで足りるので、`orca skills get orchestration` の手引きは読まない。コマンドが失敗してここに答えがないときだけ読む。

## 共通

- ワーカーへの依頼文は英語でファイルツールで書き、`.orca-task/`（コミットされない）に置いて `--spec-file` / `--body-file` で渡す（ヒアドキュメントは使わない）。報告は日本語で返させる
- `worker-start` で起動したワーカーは、受領の `dispatchId` を役割と一緒に控える（再依頼、`reply`、片付けで使う）
- レビューの依頼文は cross-review スキルの「依頼する」と同じ中身にし、次の 2 つも必ず入れる
  - 指摘の全文（file:line、理由、直し方）を `worker_done` の本文に `--body-file` で入れること。要約だけだと `worker-read` でも全文が取れず、題名から直すことになる
  - 差分はファイルごとに分けて読むこと。まとめて保存した大きいファイル（`tool-results` など）を読もうとすると許可待ちで止まる

## 計画のレビュー

対象は `.orca-task/plan.md`。Gemini で計画役を受け持つ Neon に、既定の effort（Antigravity では Medium）でさせる。

```bash
orca orchestration worker-start --environment local --worktree current --agent antigravity --model gemini-4-neon --keep-open --task-title 'Review plan: <タスク>' --spec-file <依頼文> --json
```

## 実装者

モデルと effort は、判断の重さではなくコードの書きにくさで選ぶ（判断は計画で済ませる）。Claude のモデルは版つきの ID ではなくエイリアス（`opus` `sonnet`）で指定する。インストール済みの Claude Code が知る最新版に解決される。

| 実装者 | 当てはまる変更 |
|---|---|
| `sonnet`・既定 | 計画どおりにコードを書く、ふつうの変更 |
| `sonnet`・`low` | 1 つの規則を多くのファイルに当てるだけの変更（改名、import の付け替え）で、間違えれば型検査やテストが落ちるもの |
| `opus`・既定 | 計画が決まっていても書くのが難しい（アルゴリズム、並行処理、型の込み入った作り替え）。処理の順番や境界まで計画に書けたなら `sonnet`・既定で足りる。長い履歴を持つ自分より、新しい文脈に書かせるほうが安い |
| `opus`・既定 | 間違えると戻しにくく、テストでも気づきにくい（認証・認可、DB マイグレーション、インフラの破壊的変更）。方針の承認（SKILL.md の「2. 計画の確認とレビュー」）は別に要る |

```bash
orca orchestration worker-start --environment local --worktree current --agent claude --model <モデル> [--effort low] --keep-open --task-title 'Implement: <タスク>' --spec-file <依頼文> --json
```

段階を分けた大きいタスクでは、1 段階が終わるたびに実装者を起動し直す。同じ実装者に `send` で続けると文脈が積み上がり、前に読んだことの想起が落ちる。目安は 30 万トークン（`kmdkuk/obsidian-checklist-sync#58` では 2 段階と修正 2 回を同じ実装者で続け、184 回・32 万まで伸びた）。

依頼文に入れること:

- `.orca-task/plan.md` に従ってコードと文書を変える。コミット、push、PR の作成はしない
- 計画にない判断が要るとき、計画どおりでは検証が通らないときは、自分で決めずに `ask` で聞いて待つ
- ほかのエージェントを起動しない
- 既存のテストの期待値を緩めない、消さない、スキップしない。テストのほうが間違っていると思ったら `ask` で聞く
- 打ち切りの条件: 次のどちらかに当たったら、それ以上直さずに `worker_done` を失敗（`--outcome failed`）として送る。整形と lint だけの失敗、環境が原因の失敗は数えない
  - 直したのに、同じテストかビルドが同じ原因で 2 回続けて落ちた
  - 直して検証する往復が 3 回に達しても通らない
- 打ち切ったときの報告: 最後に落ちたテスト名とエラーの要点、試したことと直らなかった理由、原因の仮説（推測と分かるように書く）
- プロジェクトの検証コマンドを通す。まとめて流すコマンド（`pnpm check`、`make test` など）が直列で遅いときは、書き換えを伴わない検査（lint、型検査、ビルド、テスト）を別々のコマンドに分けて並列で流す。一度だけ落ちるテストは再実行して、不安定さか本当の失敗かを報告する
- 調査や検証のコマンドは短く分け、ファイルの書き換えと検証を 1 つのコマンドにまとめない（長い複合コマンドは許可待ちで止まる）
- タスクと関係のない問題は直さず、報告に書く
- 報告: 変えたファイル、検証の結果、計画から外れたこと、範囲外で気づいたこと

実装者の `ask`（`question`）には、計画を書いた自分が答える: `orca orchestration reply --id <message_id> --body-file <答え>`。ユーザーに聞く必要があれば、先に `orca orchestration send --to dispatch:<dispatchId> --thread-id <message_id> --subject 'Asking the user' --body '<聞いていること>'` で待ってもらう。答えに合わせて `.orca-task/plan.md` も直す。

## 差分のレビュー

範囲は `git diff origin/<デフォルトブランチ>...HEAD`。PR を作る前のローカルのコミットに対して行う。モデルと effort は、品質の基準を満たす最も低い段階を選ぶ（Gemini API の公式の指針）。

上から順に、最初に当てはまる行を選ぶ。行数は `git diff --stat` の追加と削除の合計で数え、テスト・文書の行は数えない（設定ファイル・CSS・ワークフロー定義は実コードに数える）。

| レビュー担当 | 当てはまる差分 |
|---|---|
| レビューを出さない | 実コードの変更が 0 行（テストと文書だけ）で、自動レビュー（Codex など）が付くリポジトリ |
| `gemini-helium`・`low` | 文書だけ、または実コードの変更が 30 行ほどまで |
| `gemini-4-neon`・既定（Medium） | それ以外のコードの差分 |

Antigravity の枠が足りずレビューを出せないときは、ユーザーに確認してから Claude に替える。モデルは差分の規模で決める: 文書だけ・数行なら `sonnet`・`low`、ふつうのコードなら `sonnet`・既定、設計に関わる大きい差分なら `opus`・既定。

指摘を判断するときは、一次情報（ソース、公式文書）で確かめる:

- 指摘が前のレビューや依頼の前提と食い違うときは、確かめてからどちらを採るか決める
- 長いページの要約は、後半が推測で埋まることがある。事実の根拠にするなら該当箇所を直接読む
- 依頼の前提になっている、ユーザーの報告した挙動は、レビューを待たず最初に実物で確かめる
- **レビュー担当が実機や他実装の挙動を断定したら、その実機があるか確かめて測る。** 手元に入っていることが多く（`nvim --headless -u NONE`、headless Chromium、CLI の `--help`）、数十秒で裏が取れる。測らずに採ると、要らない制限や誤った条件を足すことになる

見落としや判断の誤りがあれば [escalation.md](escalation.md) の「レビュー担当と担当者」に従う。

```bash
orca orchestration worker-start --environment local --worktree current --agent antigravity --model <モデル> [--effort low] --keep-open --task-title 'Review diff: <タスク>' --spec-file <依頼文> --json
```

## ワーカーを閉じる

- レビュー担当は、結果を受け取って再レビューが要らないと決めたら `orca orchestration worker-release --dispatch <dispatchId>` で閉じてよい。実装者はレビューの指摘を戻すために、マージまで開いておく
- マージ後やタスクをやめるとき: `worker_done` 済みは `orca orchestration worker-release --dispatch <dispatchId>`、終わっていないものは `orca orchestration worker-stop --dispatch <dispatchId>`
