# 途中から引き継ぐ PR

PR ができた後のタスクを渡す・受け取るときに読む。渡す側がそろえ、受け取った担当者が確かめる。

- PR の本文に「レビューを受けて直したこと」と「見送ったものとその理由」がある。なければ、渡す側が分かる範囲で足す
- 未解決のレビュースレッドが残っていない。残っていれば、渡す前に対応するか、見送る理由を本文に書く
- レビューの結果が残っている（`.orca-task/` ごと渡すか、PR の本文に書く）

受け取った担当者は、そろっていないものをユーザーに伝えてから先に進む。

## 未解決のレビュースレッドを取る

`gh pr view --json reviewThreads` という項目はないので GraphQL で取る。自動レビュー（Codex など）の指摘もここに出る。

```bash
gh api graphql -f query='query($owner:String!,$repo:String!,$number:Int!){repository(owner:$owner,name:$repo){pullRequest(number:$number){reviewThreads(first:50){nodes{isResolved path line comments(first:1){nodes{author{login} body}}}}}}}' \
  -F owner=<owner> -F repo=<repo> -F number=<番号> \
  --jq '.data.repository.pullRequest.reviewThreads.nodes[] | select(.isResolved | not)'
```
