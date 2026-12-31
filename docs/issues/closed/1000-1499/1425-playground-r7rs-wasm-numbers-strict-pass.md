---
ID: 1425
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-31
---

# [BUG/SEC] `test_playground_r7rs_wasm` の `6.2 Numbers` が `#!fuel=400000` 内で完走し、古い `fuel limit exceeded` 期待アサーションが失敗する問題の修正 (ID: 1425)

## 1. 概要 / Summary
コミット `f5eac5f`（[Issue #1424](./1424-ci-zero-gauche-symtab-test-split.md)）のプッシュ後、`Proteus CI & Self-Hosting Gates`（Run [`52887495794`](https://github.com/proteus-lang/proteus/actions/runs/52887495794)）の Job 1 が Steps #1–#12（`pre-commit`・3 段階ブートストラップ・`verify_symtab_collisions`・`test_srfi_extended`）をすべて通過したうえで、Step #13（`Wasm32 & Browser Playground E2E Gates`）の `test_playground_r7rs_wasm` で失敗した。

### 再現手順 / Steps to Reproduce
1. `USE_GOSH=0 make test_wasm_e2e`（または `bash tests/backend/test_playground_r7rs_wasm.sh`）を実行。
2. 他の 10 スイートはすべて PASS するが、`6.2 Numbers` が以下のエラーで終了する:
   `AssertionError [ERR_ASSERTION]: 6.2 Numbers expected bounded fuel exit, got rc=0 out=FAIL: (make-polar 1 1) exp=0.54030230586814+0.841470984807897i got=0.540302305869+0.841470984806i / 218 passed, 1 failed`

### 再現環境 / Environment
- GitHub Actions `ubuntu-24.04`（Run `52887495794` / Job `163731167507`）
- ローカル Linux x86-64（Node.js v18.19.1）

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [test_playground_r7rs_wasm.sh](../../../../tests/backend/test_playground_r7rs_wasm.sh)
- [x] [README.md](../../README.md)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
- [`test_playground_r7rs_wasm.sh`](../../../../tests/backend/test_playground_r7rs_wasm.sh) の `6.2 Numbers` 分岐（142–147 行目）は、`proteus-vm.wasm` が `#!fuel=400000` を超えて `fuel limit exceeded` を返すことをハードコード期待していた。
- 実際には `proteus-vm.wasm` が `6.2 Numbers` 全 219 件を `#!fuel=400000` 以内・`rc=0` で完走できるようになっていた。
- また `%test-equal?`（60–67 行目）の許容誤差 `0.001` 比較が `(real? a) (real? b)` のみに限定されていたため、`(make-polar 1 1)` の非正確複素数丸め差（`< 2e-12`）が 1 件の FAIL となっていた。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: なし。
* **恒久対策 (Permanent Fix)**:
  1. `%test-equal?` を有限非正確複素数（`real-part` / `imag-part` それぞれ許容誤差 `0.001`）対応へ拡張する。
  2. `6.2 Numbers` の古い `fuel limit exceeded` 期待アサーションを撤廃し、レイテンシ上限（`< 5000ms`）＋ `mustBePerfect`（`rc=0`, `0 failed`）へ厳格昇格する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1425-playground-r7rs-wasm-numbers-strict-pass`

1. [`test_playground_r7rs_wasm.sh`](../../../../tests/backend/test_playground_r7rs_wasm.sh) の `%test-equal?`・`mustBePerfect`・`6.2 Numbers` 分岐を更新する。
2. `bash tests/backend/test_playground_r7rs_wasm.sh` および `bash .githooks/pre-commit` で検証し、コミット・マージ・プッシュ後に GitHub Actions 全ジョブ `success` を確認する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `bash tests/backend/test_playground_r7rs_wasm.sh` で `6.2 Numbers` が `219/219`（`0 failed`, `< 5000ms`）で PASS し、全セクション・プローブ・サンプルが PASS すること
- [x] `bash .githooks/pre-commit` が PASS すること
- [x] プッシュ後の GitHub Actions 全ワークフロー・全ジョブが `success` になること

---

## 7. 実装結果・検証エビデンス
- `test_playground_site_e2e`: `4/4 groups PASS`（25 アセット HTTP 200）
- `test_playground_r7rs_wasm`: 全 20 セクション（`6.2 Numbers` 厳格 `219/219` 含む）・コンパイラプローブ・`#1267` サンプル検証（プッシュ前に実測）
