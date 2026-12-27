# 利用枠の段階ごとの扱い

SKILL.md の「利用枠」の続き。`status` が `ok` でないときに読む。
段階としきい値は `~/MyDotFiles/ai/README.md` の「利用枠のガード」。`no-new-work` 以上では hook も止める。

- メイン: worktree を作る前に確かめる。`claude` が `ok`・`unknown` なら 4 件まで、`low` なら進行中を含めて 2 件まで。`no-new-work` 以上なら振り分けず、リセットをユーザーに伝える
- タスク担当者: 計画レビュー・実装者・PR レビューを起動する前と、マージの前に確かめる
  - `claude` が `low`: Claude のサブエージェントを使わない。実装者は 1 人
  - `claude` が `no-new-work`: Claude の実装者を新しく起動しない。起動済みの実装者か、自分で編集するタスクなら自分で、今の段階を終える。次の段階に進む前に、ユーザーにリセットを伝えて、待つか聞く
  - `claude` が `stop`（または hook に止められた）: 実装者に `send` で編集を止めて報告させる。handoff スキルで引き継ぎメモを書き、push 済みかどうかとリセットをユーザーに伝えて区切る
  - `antigravity-gemini` が `no-new-work` 以上: Antigravity のレビューを起動しない。リセットを待つか、Claude にレビューさせるか（Claude の枠を使う）をユーザーに聞く
  - 再開: リセットの後、ユーザーが担当者のセッションで再開を頼む。`status` で段階を確かめ、handoff スキルの「再開する」に従う。閉じたワーカーは `send` で再開できる
- リセット待ちで止めたときも、控えたリセット時刻だけに頼らない。**再開のたびに `status` を見直す。** 時刻より早く空いていることがある（`kmdkuk/sabawner#492` と `#493` はどちらも、控えた 12/26 18:58 を待っていたが 12/25 の時点で使用量 2% に戻っていて、ユーザーに言われるまで気づけなかった）
- `claude` が `no-new-work` 以上で `antigravity-claude-gpt` に余裕があれば（`ok`・`low`）、Antigravity のワーカーを `--model claude-opus-5-5` で起動する選択肢をユーザーに出す（枠は別）
- モデルと effort は残量で下げない。下げるくらいなら、枠を使い切るか止める
- 止めるのをやめる（`agent-usage disable`、`~/.cache/agent-usage/disabled` の作成）のはユーザーだけ。エージェントは自分でしない
- `status` の確認と `worker-start` を同じコマンドにまとめない。結果を読んでから起動する
