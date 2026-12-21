# つまずきやすいところ

思ったとおりに進まないときに読む。

- **Plan Mode で始まる**: Claude Code が既定で Plan Mode の環境では、担当者は計画をまず Plan Mode の提案としてユーザーに見せることになる。これを「2. 計画の確認」とし、承認されてから `.orca-task/plan.md` を書いて先に進む
- **Antigravity の報告が止まる**: `worker_done` を送る `orca orchestration send` で Antigravity が許可を求めることがある。許可はユーザーがレビュー担当の端末で答える。エスカレーションに `--report-path` が出ていれば、そのファイルを読んで先に進めてよい。そのワーカーは終わっていない扱いで残るので、片付けでは `worker-stop` で閉じる
- **実装者の許可の画面**: 実装者がテストなどで許可を求めると、画面は実装者の端末に出る。ユーザーに、どの端末で何を許可するかを伝える
- **許可の画面の選択肢**: 2 番目以降は今後も確認なしにする設定を含むことがある。今回だけなら 1 番目を選ぶよう伝える
- **worktree の二重作成**: `orca worktree create` は失敗に見えても再実行しない。`grep` で出力の一部だけを見ると成功を見落としやすい。`orca worktree list --json` で確かめてから判断する。二重にできたら、作ったばかりの側を `orca worktree rm` で消す
- **worktree を自分で作らない**: Orca に作らせる。Claude Code の Agent ツールの worktree（`.claude/worktrees/`）は Orca の画面に出ず、セッションも紐づかない
