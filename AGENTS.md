# MyDotFiles

## 言語
- PR、Issue、ドキュメントは日本語で書く（コミットメッセージとコードコメントは英語）

## 検証
- `./scripts/verify.sh`（Windows は `./windows/scripts/verify.ps1`）。`setup.sh` 済みの環境が前提
- シェルスクリプトだけなら `./scripts/lint-shell.sh`
- AI エージェント向けの設定だけなら `./scripts/setup-ai.sh --check`
  - worktree では配布先のリンクがメインの clone を指すため、必ず失敗する。`./scripts/setup-ai.sh --home <一時ディレクトリ>` で配ってから `./scripts/setup-ai.sh --check --home <同じディレクトリ>` で確かめる

## 決まりと落とし穴
- ホームの設定ファイルはこのリポジトリへのリンク。直すのはリポジトリ側
- シェル起動時に master が自動で pull されるので、master に壊れた状態を入れると全環境に届く
- シェルスクリプトは macOS 標準の bash 3.2 でも動かす
- AI エージェント向けの設定の正本は `ai/`。変更の仕方は `ai/README.md`
