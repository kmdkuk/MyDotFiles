---
name: kind-check
description: kind のクラスタで変更を実際に動かして確かめる。並行作業とクラスタを取り合わないよう、使用中かを確かめ、専用の名前・イメージのタグ・KUBECONFIG を使い、終わったら必ず消す。「kind で確かめて」「クラスタで動かして」と言われたときや、Kubernetes のコントローラー・マニフェスト・RBAC の変更を手元で検証するときに使う。
---

# kind での検証

kind のクラスタは worktree をまたいで共有される。名前が同じなら、別のタスクのクラスタをそのまま壊す。

## 1. 使えるか確かめる

```bash
docker info >/dev/null 2>&1 && echo ok || echo no-docker
kind get clusters
```

- `permission denied` になるときは、セッションが docker グループへの追加より前に始まっている。`sg docker -c '<コマンド>'` で実行する。それでもだめなら、手元での検証はあきらめて CI に任せることをユーザーに伝える
- `kind get clusters` に何か出たら、それが誰のものかを確かめる。リポジトリの `e2e/Makefile` などが固定の名前を使っていることが多く、並行タスクが使っている可能性が高い

## 2. 既にクラスタがあるとき

| 状況 | すること |
|---|---|
| 持ち主が分かり、まだ使っている | 相手のセッションに引き継ぎを頼むか、終わるのを待つ。勝手に使わない |
| 引き継いだ | 使う前と後に相手へ知らせる。Deployment やイメージを差し替えるなら、元の状態を控えてから変える |
| 持ち主が分からない | ユーザーに聞く。消してよいかを自分で判断しない |

持ち主の見分けに、プロセスの cwd だけを根拠にしない（別のセッションを持ち主だと誤って伝えたことがある）。クラスタの中身（namespace、イメージのタグ）と、各セッションの作業内容を突き合わせる。

## 3. 自分で建てる

名前・イメージのタグ・kubeconfig を worktree ごとに分ける。3 つとも分けないと、並行タスクとぶつかる。

```bash
CLUSTER="<タスク名>-$(date +%s)"
export KUBECONFIG="$(mktemp -d)/kubeconfig"
trap 'kind delete cluster --name "$CLUSTER"' EXIT
kind create cluster --name "$CLUSTER" --kubeconfig "$KUBECONFIG"
```

- `--kubeconfig` を付けると、そのファイルだけが使われ、`~/.kube/config` には混ざらない（kind の公式文書）
- `trap ... EXIT` を最初に置く。途中で落ちてもクラスタが残らない
- イメージは `kind load docker-image <image>:<専用タグ> --name "$CLUSTER"`。`latest` を使うと、共有しているクラスタで相手のイメージを上書きする
- Kubernetes の版を固定するときは `--image kindest/node:v<版>`。リポジトリの CI が使う版に合わせる

## 4. 確かめる

- 待ちは `kubectl wait` を使い、自作のループには必ず回数か時間の上限を付ける。上限がないと、条件を満たさないまま制限いっぱいまで空回りする
- controller を入れ直した直後は webhook が応答しないことがある。`kubectl wait --for=condition=Available deploy/<名前>` を挟んでから、webhook を使う操作に進む
- CRD を入れていないクラスタでは `kubectl auth can-i <resource>.<group>` が常に `no` を返す。RBAC を確かめるなら SubjectAccessReview を直接作る
- サーバーが起動しない、系列が出ないときは、まず対象の既定値を疑う（自動停止・自動休止の設定が有効で眠っていることがある）
- 認可の検証は「誰が、何を持って、どうなったか」を表にする。拒否される側（権限なし、証明書なし）も必ず入れる。通った例だけを報告すると、ユーザーに「拒否されるべき経路は確かめたか」と聞き返される

## 5. 片付け

- 自分で建てたものは消す（`trap` が効いていれば自動）。`kind delete cluster --name <名前>` は、存在しないクラスタでもエラーにならない
- 引き継いだものは消さない。相手に返すか、相手も終わっていればユーザーに確認してから消す
- `KUBECONFIG` に使った一時ディレクトリも消す

1 回 10 分前後かかる確認が続くなら、クラスタを建てずに済まないかを先に考える。コンテナ単体や、対象のバイナリを一時ディレクトリで動かすだけで足りることがある。
