---
name: browser-visual-check
description: 開発サーバーを立て、Playwright で画面を実際に開いて確かめる。複数の画面幅のスクリーンショット、要素の実測値（高さ・位置）、コンソールのエラー、演出の時系列をミリ秒で取る。「画面で確かめて」「見た目を見て」「スクリーンショットを撮って」と言われたときや、レイアウト・アニメーション・再生やタイピングの演出を変えたときに使う。
---

# 画面で確かめる

jsdom のテストでは分からないこと（CSS の高さ、仮想化、StrictMode の二重マウント、演出の速さ、コンソールの汚染）を、実機のブラウザで測る。

- 対象は開発サーバー（`pnpm dev` など）。ビルド済みを見たいなら `pnpm preview`
- スクリプトは使い捨て。`/tmp/<名前>/` に置き、終わったら消す。リポジトリには残さない
- 測った値は報告に数字で書く（高さ、何 ms、何件）。「崩れていない」だけでは確かめたことにならない

## 1. 開発サーバー

すでに動いていないか先に見る。Vite 8 は同じプロジェクトの二重起動を `vite:command-lock` で止めるので、ポートを変えても起動しない。

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:5173/
```

- 動いていて自分が起動したものでなければ、そのまま使う（読むだけなので壊さない）。止めない
- 動いていなければ自分で起動し、**自分が起動したものだけを最後に止める**

```bash
pnpm dev --port <ポート> > /tmp/<名前>/dev.log 2>&1 &
```

起動を `sleep` で待たず、`curl` が 200 を返すまで待つ。ログに `error when starting dev server` が出ていないかも見る。

## 2. スクリプトを置く

`/tmp` のスクリプトから `playwright` を import すると ESM の解決に失敗する。プロジェクトの `node_modules` へ symlink を張る。

```bash
mkdir -p /tmp/<名前> && ln -sfn "<リポジトリ>/node_modules" /tmp/<名前>/node_modules
node /tmp/<名前>/probe.mjs http://localhost:<ポート>/
```

`.mjs` にする（`.js` だと CommonJS と解釈されて `import` が落ちる）。

## 3. 測る

### 複数の画面幅と要素の実測値、コンソールのエラー

レイアウトの崩れと、親の高さを無視して伸びる要素を見つける。

```javascript
import { chromium } from 'playwright';
const url = process.argv[2];
const b = await chromium.launch();
const errs = [];
for (const w of [1280, 420]) {
  const p = await b.newPage({ viewport: { width: w, height: 800 } });
  p.on('console', (m) => m.type() === 'error' && errs.push(`[${w}] ${m.text()}`));
  p.on('pageerror', (e) => errs.push(`[${w}] ${e.message}`));
  await p.goto(url, { waitUntil: 'networkidle' });
  const box = await p.locator('<セレクタ>').first().boundingBox();
  await p.screenshot({ path: `/tmp/<名前>/${w}.png` });
  console.log(JSON.stringify({ width: w, box }));
  await p.close();
}
await b.close();
console.log('console errors:', errs.length ? errs : 'none');
```

- `pageerror` も拾う。React の例外は `console` には出ないことがある
- スクリーンショットは Read ツールで見る。1 枚で数千トークンかかるので、枚数は必要な分だけ

### 演出の時系列（ミリ秒）

タイピング、再生、アニメーションの「体感」を数字にする。**スクリーンショットの連写では測れない**（1 枚 100ms 以上かかり、速い演出を取りこぼす）。ページの中で MutationObserver を仕掛け、あとからまとめて取り出す。

```javascript
await p.evaluate((s) => {
  window.__log = [];
  const t0 = performance.now();
  const el = document.querySelector(s) ?? document.body;
  new MutationObserver(() =>
    window.__log.push({ t: Math.round(performance.now() - t0), len: el.textContent.length }),
  ).observe(el, { childList: true, subtree: true, characterData: true });
}, '<セレクタ>');
// ここで操作する（p.keyboard.type / p.locator(...).click() など）
await p.waitForTimeout(<待つ ms>);
const log = await p.evaluate(() => window.__log);
```

間隔の中央値、しきい値を超えた回数、全体の長さを出す。生の配列を全部出さない（文脈を食う）。

### 仮想化された一覧の全件

CodeMirror など行を仮想化する実装では、DOM に見えている行しかない。スクロールしながら集める。

## 4. 後始末

1. 自分が起動した開発サーバーをプロセス id で止める（他人のものは止めない）
2. `/tmp/<名前>/` を消す
3. `git status` で、リポジトリに何も残っていないことを確かめる

## 落とし穴

- `waitFor` は、最後の文字が入った時点で抜ける。その後に走る検査（ドリフトの警告など）は見落とす。待つ対象を明示する
- 前のテストのマウス位置が残り、hover の色で落ちることがある。測る前に `p.mouse.move(0, 0)`
- `getComputedStyle` では擬似要素（`::-webkit-progress-value` など）の色は取れない。スクリーンショットのピクセルを見る
- `node_modules` を symlink で共有した worktree で、Vitest の browser モードを同時に走らせない（片方が起動できない）
