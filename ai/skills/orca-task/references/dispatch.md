# メイン: 振り分けの詳細

SKILL.md の「メイン: 振り分け」の続き。

## worktree とタスク担当者を作る

`git fetch` してから、`orca repo list --json` でリポジトリの id、`git symbolic-ref refs/remotes/origin/HEAD` でデフォルトブランチ（`refs/remotes/origin/master` なら `master`）を確かめる。

担当者は `--surface chat` でチャットとして起動する（Orca の設定が CLI だと端末になり、読みにくく、`orca agent send` も届かない）。Orca の画面でその worktree を開けば、担当者と、担当者が起動したセッションが見える。

```bash
orca worktree create --repo id:<repoId> --name <短い名前> --base-branch origin/<デフォルトブランチ> --issue <番号> --no-parent --agent claude --surface chat --model opus [--effort low] --prompt '<依頼>' --json
```

作成の結果は `--json` の出力全体（`ok` と `result.worktree.path`）で確かめる。`grep` で一部だけを見ると成功を見落としやすい。失敗に見えても再実行しない（同じ名前の worktree と担当者が二重にでき、名前に `-2` が付く）。まず `orca worktree list --json` か `orca worktree ps` で、できているかを確かめる。二重にできたら、作ったばかりの側を `orca worktree rm` で消す。

worktree は Orca に作らせる。Claude Code の Agent ツールの worktree（`.claude/worktrees/`）は Orca の画面に出ず、セッションも紐づかない。

依頼は短くてよい: 「orca-task スキルのタスク担当者として、Issue #<番号>（またはタスクの説明）を進めて。デフォルトブランチは <名前>」。`low` にしたときは「effort は low（理由）」を添える。Issue がなければ `--issue` を外す。

依頼文に版や設定などの事実を書くときは、`git fetch` してから `git show origin/<デフォルトブランチ>:<パス>` で確かめる。メインの作業ツリーは遅れていることがあり、古い値を事実として渡すと担当者がそこから計画を立てる。

作った worktree で `make setup` や検証を実行しない。Orca の自動セットアップと同時に走って、依存の導入が中途半端なまま終わることがある。確かめたいことがあれば担当者に頼む。

## タスク担当者の effort

- ふつうは既定（`--effort` を付けない）。既定はそのモデルで大半のタスクに合うよう調整されている
- 直す内容が決まっていて機械的に変えるだけ（誤字、文言、設定値、依存の版上げ、内容の決まった文書変更）なら `low`
- 振り分けの時点で既定より上げない。上げるのは結果が外れたとき（[workers.md](workers.md) の「外れたときの上げ方」）
- 文書だけの変更（スキル、README、設定の説明など）は `low` か既定にする

## 並行と進み具合

- 並行は 4 件まで。同じファイルを触るタスクどうしは、マージの順番と衝突をユーザーに伝える
- 振り分けるたびに、進行中のタスクが触るファイルと、変える関数・型の名前を控える。重なるタスクは同時に出さず、先のタスクがマージされてから出す。あとから rebase するほうが高くつく（`kmdkuk/sabawner#471` は rebase 3 回・CI 5 回。毎回 `NewServerUsecase` の引数と生成物が衝突した）
- 連番のファイル（ADR など）を足すタスクには、振り分けのときに番号を割り当てて依頼文に書く。`git show origin/<デフォルトブランチ>:<ディレクトリ>` で一覧を見てから決め、同時に出すタスクには別々の番号を渡す。やめたタスクの番号は欠番のままでよい（`kmdkuk/sabawner#447` は ADR 0009 を並行中の PR に取られて付け直した）
- 上限に達したら、空くまで待つか、進行中のタスクとファイルが重ならない小さい変更なら承諾を取って超えるかを、ユーザーに聞く
- 進み具合を聞かれたら `orca worktree ps` でまとめる。タスクへの指示はタスク担当者に直接してもらう
