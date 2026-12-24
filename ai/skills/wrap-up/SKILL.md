---
name: wrap-up
description: 作業の終わりに、振り返りを残し、Obsidian に記録し、ワーカー・ブランチ・worktree を片付ける。「片付けて」と言われたときと、PR をマージした後（作業をやめたときも）に使う。orca-task を使わなかった作業（Claude Code の worktree での直接の作業など）でも使う。作業ブランチも worktree もないセッション（デフォルトブランチでの相談・調査・振り分けなど）では、依頼された作業が終わった区切りで、頼まれなくても「記録だけ」に使う。
---

# 作業の片付け

記録を先に済ませ、削除を最後にする。Orca の worktree を消すと、その中にいる自分のセッションも止まり、そのあとは何もできない。

1. 振り返り
2. Obsidian への記録
3. 片付け

ユーザーが「片付けは後で」と言ったら 1〜2 だけ行う。あとで頼まれたら 3 を行う。

## 記録だけ（作業ブランチも worktree もないセッション）

デフォルトブランチなどで相談・調査・振り分けをしたセッションでは、1 と 2 だけを確認なしで行う。3 は行わず、ブランチや worktree に触らない。ただし、このセッションで worktree を作って自分で直したなら、その worktree は 3 で片付ける。

- 行うとき: 依頼された作業が終わった区切り（振り分けが済んだ、調査や相談の結論が出たなど）。ユーザーの返事を待っている途中や、単発の質問に答えただけのときは行わない
- 行わない人: ワーカー（実装者、レビュー担当）、サブエージェント、orca-task のタスク担当者。タスク担当者は、マージした後かタスクをやめるときに 1〜3 を行う
- 1 の振り返りは、材料（つまずき、ユーザーの介入、スキルと違う判断、スキルを直す案、スキル候補）があるときだけ書く。なければ Obsidian だけに記録する
- 二重に書かない
  - 振り分けたタスクの中身は担当者が書くので、振り分けや相談でしたことと決めたことだけを書く
  - ほかのスキルが Daily に書いたこと（merge-ready の結果など）は書かない
  - 同じセッションの 2 回目以降は、前回の記録より後の分だけを書く。なければ何もしない
- Plan Mode などで書き込めないときは、記録のために抜けようとせず、記録していないことを伝える。書き込めるようになったら、次の区切りでまとめて記録する
- 最後に、記録した先（ノート名か Daily の 1 行、コメントの URL）を一言で報告する

## 1. 振り返り

スキルを直す材料を残す。スキルはここでは直さない（直すのは skill-review スキル）。マージせずに作業をやめたときも残す。

- 置き場所: `kmdkuk/MyDotFiles-private#1`（「エージェント作業の振り返り」）にコメントで足す。MyDotFiles は公開リポジトリなので、private なリポジトリの話を書かないよう、こちらに置く
- 書き方: 日本語で 3〜5 行。ほかの環境で読んでも分かるように、リポジトリ、Issue、PR を名前と番号で書く。番号は `` `kmdkuk/hasrange#82` `` のようにバッククォートで囲む（囲まないと、言及した Issue や PR すべてに、この Issue からの言及が表示される）。秘密情報は書かない
- 項目:
  - タスクと進め方。orca-task なら、選んだ effort と実装者（担当者が自分で書いたかどうか）。それ以外なら、使ったスキル
  - つまずいたこと、ユーザーが介入したこと、スキルと違う判断をした場面とその理由
  - トークンの量（分かる範囲で）: Claude の会話記録（`$CLAUDE_CONFIG_DIR` か `~/.claude` の `projects/` の下で、作業したディレクトリのパスに当たるディレクトリの `*.jsonl`）の `usage` から、呼び出し回数と最後の文脈の大きさ。orca-task なら担当者と実装者を分ける。取れなければ省く
    - 文脈が大きかったときは、何が重かったかも 1 行書く（最初に全文で読んだ、サブエージェント、大きいファイルの出力など）。skill-review はこの記述からトークンの浪費を拾うので、量だけでは直す材料にならない
  - スキルを直す案があれば 1 行で
  - スキル化の候補があれば、行頭を `スキル候補:` にして 1 件 1 行で（下の「スキル化の候補」）

コメントを足したら、前回の見直し（「ここまで見直した」のコメント）より後の振り返りの数を数える。5 件以上なら、ユーザーへの報告に「skill-review の見直しどき」と一言添える。Orca の worktree を片付けるときは、片付けの前の報告に含める。

### スキル化の候補

作業中に気づいたらメモしておき（orca-task なら `.orca-task/skill-candidates.md`）、振り返りに写す。書式: `スキル候補: <新規|分割> <名前案> — <何をする手順か>。<根拠>`

- 新規: この作業で手順を組み立て直したもの、同じ手順を繰り返したもので、ほかのタスクやリポジトリでも使えそうなもの（例: 特定のツールの使い方、検証の手順、調査の進め方）。リポジトリ固有の手順は、そのリポジトリのスキルか文書の候補として書く
- 分割: スキルのうち、毎回は読まなくてよい部分、ほかの場面でも使う部分
- 根拠には、手間を具体的に書く（何回繰り返したか、手順を探すのに使ったターンやトークン、つまずいた回数）
- 候補を書くだけで、ここではスキルを作らない

## 2. Obsidian への記録

使えるスキルに obsidian-log があれば（MyDotFiles-private にだけある）、それに従ってこの作業を記録する。なければ飛ばす。

## 3. 片付け

orca-task のタスク担当者で、依頼元への通知を頼まれているなら、マージの直後に送っているはずのもの（orca-task の手順 6-5）。まだ送っていなければ、ここで何よりも先に送る。Orca の worktree を消すと自分のセッションも止まり、そのあとは送れない。

1. Orca のワーカーを起動していたら、まだ開いているものを閉じる。`worker_done` 済みは `orca orchestration worker-release --dispatch <dispatchId>`、終わっていないものは `orca orchestration worker-stop --dispatch <dispatchId>`
2. 消してよいかを確かめる。当てはまらないものがあれば、片付けずにユーザーに知らせる
   - 消すブランチがデフォルトブランチではない（`git branch --show-current` で確かめる）。デフォルトブランチは、ローカルもリモートも消さない
   - `git status --short --ignored` で、未コミットの変更と、ignore した必要なファイル（`.env.local` など）がない
   - PR をマージしたなら、`gh pr view <番号> --json state,headRefOid` が `MERGED` で、`headRefOid` が `git rev-parse HEAD` と同じ（マージ後に足したコミットがない）。squash マージではブランチのコミットがデフォルトブランチに残らないので、`git branch --merged` や `git log origin/<デフォルトブランチ>..` では判断しない
   - マージせずにやめるなら、消えるコミットがあることをユーザーが承知している（未コミットの変更は上で止める）
3. 次をユーザーに報告してから消す。片付けてよいかは聞かない（2 で止めているので、消えて困るものは残らない）
   - 振り返り: 1 で足したコメントの URL と、書いた要点
   - 2 で確かめた結果（未コミットの変更や ignore したファイルの有無、PR の状態と `headRefOid` の一致）
   - 消すもの: リモートのブランチ、ローカルのブランチ、worktree（パス）
   - 「skill-review の見直しどき」なら、そのこと

   例外: いま自分がいる Orca の worktree を消すときだけは、先に聞く。消すと会話が終わり、報告を読んでもらえないため
4. リモートのブランチが残っていれば（`git ls-remote --heads origin <ブランチ>` に出る）、マージしたときは `git push origin --delete <ブランチ>` で消す。Orca の worktree は消すとやり直せないので、必ず 5 より前に行う
5. worktree の種類に合わせて、ローカルのブランチと worktree を消す。上から順に、当てはまる最初のものを使う

| 種類 | 見分け方 | 消し方 |
|---|---|---|
| Claude Code の worktree | このセッションの EnterWorktree で作った（`.claude/worktrees/` の下） | 下の「Claude Code の worktree」 |
| Orca の worktree | `orca worktree current --json` が成功し、`result.worktree.isMainWorktree` が `false` | 下の「Orca の worktree」 |
| 手で作った worktree | `git rev-parse --git-dir` と `--git-common-dir` が違う（ほかのセッションの EnterWorktree で作ったものも含む） | 下の「手で作った worktree」 |
| worktree ではない作業ブランチ | 上のどれでもなく、今のブランチがデフォルトブランチではない | デフォルトブランチに切り替えて `git pull --rebase` し、`git branch -D <ブランチ>` |
| 外にある Orca の worktree | 今はメインの clone にいて、このセッションで作った Orca の worktree が別の場所にある | 下の「外から Orca の worktree を消す」 |
| デフォルトブランチ | 上のどれでもない | 何も消さない（上の「記録だけ」） |

### Claude Code の worktree

ExitWorktree を `action: "remove"` で呼ぶ。worktree とブランチの両方を消し、セッションを元のディレクトリに戻す。

- squash マージ後や、マージせずにやめるときは、コミットが元のブランチにないと言って断られる。2 で確かめてあれば、`discard_changes: true` で呼び直してよい。確かめていなければユーザーに聞く
- ブランチを消せなかったと結果に出たら、`git branch -D <ブランチ>` で消す

### Orca の worktree

1. `orca worktree current --json` で `result.worktree.id`（`<repoId>::<path>`）を控える
2. `git checkout --detach` してから `git branch -D <ブランチ>` でローカルのブランチを消す（`orca worktree rm --delete-branch` は、マージを Orca が確かめられたブランチしか消さず、squash マージのブランチは残ることがある）
3. `orca worktree rm --worktree id:<repoId>::<path> --json` で worktree を消す。`current` は指定できない。Orca は中のセッションを自分も含めて止めてから消すので、これを最後のコマンドにする。`--force` は使わない

消したあとに `detached-<worktree 名>-<短縮 SHA>` というブランチが残ることがある（Orca が detached HEAD を失わないよう保存する）。ここでは自分のセッションが止まるので確かめられない。次に同じリポジトリで片付けるとき、下の「残ったブランチ」で一緒に消す。

### 外から Orca の worktree を消す

自分はその中にいないので、消してもこのセッションは止まらない。

1. `orca worktree list --json` で、消す worktree の `id`（`<repoId>::<path>`）とブランチを確かめる
2. 上の「2. 消してよいかを確かめる」は、`git -C <worktree のパス>` を付けて行う
3. `git -C <worktree のパス> checkout --detach` してから、メインの clone で `git branch -D <ブランチ>` を実行する
4. `orca worktree rm --worktree id:<repoId>::<path> --json` で worktree を消す。`--force` は使わない
5. 下の「残ったブランチ」を確かめる

### 残ったブランチ

Orca の worktree を消したあと、`detached-<worktree 名>-<短縮 SHA>` というブランチが残ることがある（detached HEAD を失わないよう保存される）。自分が消した分だけでなく、前の片付けで残った分も溜まる。

```bash
git branch --list 'detached-*'
```

出てきたものは、`git log --oneline origin/<デフォルトブランチ>..<ブランチ>` に残る差分がないか、差分があっても内容がデフォルトブランチと同じ（squash やリワードで取り込まれた）なら `git branch -D` で消す。`git cherry` が未マージ（`+`）と出しても、文言を変えて取り込まれていると patch-id が一致しないので、ファイル単位で `git diff <ブランチ>:<パス>` と比べ直してから判断する。

### 手で作った worktree

消す worktree の中から実行しない。コマンドごとにシェルが変わる環境では `cd` が引き継がれないので、`git -C` で元の clone を指す。

1. `git worktree list` の 1 行目で元の clone の場所を確かめる
2. `git -C <元の clone> worktree remove <path>` で worktree を消す。`--force` は使わない。断られたら理由を確かめてユーザーに知らせる
3. `git -C <元の clone> branch -D <ブランチ>` でローカルのブランチを消す
