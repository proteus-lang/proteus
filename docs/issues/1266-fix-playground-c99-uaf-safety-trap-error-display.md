---
ID: 1266
種別: Bug
優先度: Medium
ステータス: Open (New)
---

# [BUG/SEC] Playground C99「UAF 安全トラップ (Shadow Memory)」サンプルがエラー表示になる不具合の修正 (ID: 1266)

## 1. 概要 / Summary
Playground の C99 コンパイラモードでサンプル「`C99 / UAF 安全トラップ (Shadow Memory)`」（`c99-bounds-trap`）を選択・実行すると、赤色の「エラー」ステータスおよび `[LIR VM Trap: use-after-free] Heap use-after-free read (pc=(main . 11), steps=14)`（`stdout` 空）が表示され、サンプル自体が壊れてエラーになっているように見える。

ローカルの `site/playground-assets/proteus-cc.wasm` で実測したところ、LIR VM 自体は **`rc=0` かつ意図通りの決定論的 Use-After-Free 検知（Shadow Memory トラップ）** として以下を返していることを確認した:
- `TRAP\nuse-after-free\x1fHeap use-after-free read\x1f(main . 11)\x1f14\x1f\x1f(%lir-program ...)`

しかし Worker / UI 層がすべての `TRAP\n` 応答を通常のコンパイルエラーや致命的クラッシュと同一視して `ok: false` / 赤色 `error` 表示にしており、安全トラップが意図通り動作した旨の案内も表示されない。

### 再現手順 / Steps to Reproduce
1. Playground を C99 コンパイラ（LIR VM）モードで開く。
2. サンプル「`UAF 安全トラップ (Shadow Memory)`」（`c99-bounds-trap`）を選択する。
   ```c
   #include <stdlib.h>

   int main(void) {
     int *p = (int *)malloc(sizeof(int));
     *p = 42;
     free(p);
     return *p; /* Shadow Memory traps UAF deterministically! */
   }
   ```
3. 自動実行の結果、`stdout` が空のまま「エラー」ステータスと `[LIR VM Trap: use-after-free] Heap use-after-free read (pc=(main . 11), steps=14)` が赤色エラー表示になることを確認する。

### 再現環境 / Environment
- OS / Env: Browser Playground（`proteus-cc.wasm` / C99 -> LIR VM）および Node.js によるローカル `site/playground-assets/proteus-cc.wasm` 再現
- File: [site/playground-worker.js](../../site/playground-worker.js)（L922-L939）, [site/playground.js](../../site/playground.js)（L3078-L3092, L4417-L4428）

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [site/playground-worker.js](../../site/playground-worker.js)
- [ ] [site/playground.js](../../site/playground.js)
- [ ] [site/styles.css](../../site/styles.css)
- [ ] [tests/backend/test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)
- [ ] [tests/backend/test_proteus_cc_wasm_e2e.sh](../../tests/backend/test_proteus_cc_wasm_e2e.sh)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
- [site/playground-worker.js](../../site/playground-worker.js) L922-L939 が `proteus-cc.wasm` のすべての `TRAP\n` 応答を構造化メタデータ（`trapType`, `trapMsg`, `pc`, `steps`）なしの `ok: false` + プレーン文字列 `error` に変換している。
- [site/playground.js](../../site/playground.js) L3078-L3092 は `ok: false` を一律で `setStatus("error", "error")` / `resultPre[data-state="error"]` として描画し、燃料切れ（`out-of-fuel`）のような個別案内・復帰導線がないため、`use-after-free` のような「意図した決定論的メモリ安全トラップ」が不具合に見える。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: 現時点では LIR VM のトラップ自体（`use-after-free` 検知）は正常に機能しており、表示メッセージの `use-after-free` が意図通りの安全停止であることを読み取る必要がある。
* **恒久対策 (Permanent Fix)**: （`polish-issue` フェーズで詳細確定予定）Worker の `TRAP\n` 応答へ構造化 `trap` メタデータを付与し、UI 側でメモリ安全トラップ（`use-after-free` / `out-of-bounds` / `double-free` 等）を通常のコンパイル／致命的エラーと区別した専用ステータス・日英説明バッジで表示する。また必要に応じて `c99-bounds-trap` サンプルに `free(p)` 前の経過出力（`printf`）を追加して動作の途中経過を可視化する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1266-fix-playground-c99-uaf-trap-ux`

> （`polish-issue` フェーズで詳細化予定）

1. `site/playground-worker.js` の `runC99Preset` で `TRAP\n` 応答の構造化 `trap` フィールド（`type`, `message`, `pc`, `steps`）を返却する。
2. `site/playground.js` / `site/styles.css` でメモリ安全トラップ専用のステータス表示・日英案内テキスト・スタイルを追加する（`zero-CLS` 維持）。
3. 必要に応じて `c99-bounds-trap` サンプルに `malloc` / `*p = 42` / `free(p)` の途中経過出力を追加する。
4. `tests/backend/test_playground_site_e2e.sh` 等に回帰検証を追加する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] Playground で「`C99 / UAF 安全トラップ (Shadow Memory)`」を実行した際、通常のコンパイルエラーやクラッシュと明確に区別された「メモリ安全トラップ検知（正常防御）」の表示・日英説明が出ることを確認できること
- [ ] 実際の C99 コンパイルエラー・構文エラー・燃料切れ（`out-of-fuel`）の表示および復帰導線が劣化しないこと
- [ ] `test_proteus_cc_wasm_e2e`、`test_playground_site_e2e`、`verify_pages_site.py`、`verify_public_claims.py --check` および静的品質ゲートが PASS すること
