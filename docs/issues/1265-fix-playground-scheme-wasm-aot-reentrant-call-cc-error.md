---
ID: 1265
種別: Bug
優先度: High
ステータス: Open (New)
---

# [BUG/SEC] Playground Scheme の Wasm 生成（Wasm32 AOT）で再入可能・保存済み継続 (call/cc) の呼び出しがエラー (unreachable) になる不具合の修正 (ID: 1265)

## 1. 概要 / Summary
Playground の Scheme モードにおいて、以下の `call/cc` サンプルコードを実行するとエラー（`unreachable`）が発生する。

ローカル最新コード（HEAD `facba25`）で検証したところ、実行経路ごとに以下の差異を確認した:
- **`proteus-vm.wasm`（Playground「実行」ボタン）**: [Issue #1255](./closed/1000-1499/1255-fix-playground-wasm-call-cc-import-overwrite-and-toplevel-reentry.md) の修正により **PASS**（`rc=0`、例1: `24`, `0`、例2: `15`, `110`）。※ 公開サイト `proteus-lang.org` は `#1255` 未デプロイのため未反映。
- **`proteus-compiler.wasm`（Playground「Wasm 生成」ボタン → Wasm32 AOT 実行）**: **ローカル最新でも再現**。コンパイル成功（`407,337 B`）および例1（大域脱出）PASS 後、例2 の保存済み継続 `(k 100)` 呼び出し時に `RuntimeError: unreachable` で停止する。
  - `stderr`: `Error: Wasm32 AOT does not support reentrant (multi-shot) call/cc; run in Playground VM mode`

### 再現手順 / Steps to Reproduce
1. Playground を Scheme モードで開く（または共有 URL のコードを読み込む）。
2. 以下のコードを入力し、「Wasm 生成」（`proteus-compiler.wasm`）を実行する。
   ```scheme
   (import (scheme base)
           (scheme write))

   ;; 例1: 大域脱出（Early Return）
   (define (product-until-zero lst)
     (call/cc
      (lambda (exit)
        (let loop ((xs lst) (acc 1))
          (cond
            ((null? xs) acc)
            ((= (car xs) 0)
             (display "  [0を検出！残りをスキップします]")
             (newline)
             (exit 0))
            (else
             (loop (cdr xs) (* acc (car xs)))))))))

   (display "=== 例1: 大域脱出 ===\n")
   (display "結果1 (2 3 4): ")
   (display (product-until-zero '(2 3 4)))
   (newline)
   (display "結果2 (2 3 0 99): ")
   (display (product-until-zero '(2 3 0 99)))
   (newline)
   (newline)

   ;; 例2: 継続の保存と再利用（タイムトラベル / 再開）
   (define saved-cont #f)
   (display "=== 例2: 継続の保存と再利用 ===\n")
   (let ((result (+ 10 (call/cc
                        (lambda (k)
                          (set! saved-cont k)
                          5)))))
     (display "計算結果 (+ 10 x): ")
     (display result)
     (newline))

   (when saved-cont
     (display "保存した継続を 100 で呼び出します...\n")
     (let ((k saved-cont))
       (set! saved-cont #f)
       (k 100)))
   ```
3. 例1 の出力と例2 の初回結果 `15` および `保存した継続を 100 で呼び出します...` の直後に、`unreachable` でトラップし、`stderr` に `Error: Wasm32 AOT does not support reentrant (multi-shot) call/cc; run in Playground VM mode` が出力されることを確認する。

### 再現環境 / Environment
- OS / Env: Browser Playground（`proteus-compiler.wasm` / Wasm32 AOT）および Node.js `v18.19.1` によるローカル `site/playground-assets/proteus-compiler.wasm` 再現
- File: [lib/core/wasm_continuation.scm](../../lib/core/wasm_continuation.scm)（L65-L68）, [src/backends/wasm/170b_wasm_isel.scm](../../src/backends/wasm/170b_wasm_isel.scm)（L1614）

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [lib/core/wasm_continuation.scm](../../lib/core/wasm_continuation.scm)
- [ ] [src/backends/wasm/170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)
- [ ] [src/backends/wasm/170b_wasm_isel.scm](../../src/backends/wasm/170b_wasm_isel.scm)
- [ ] [src/driver/wasm_compiler_main.scm](../../src/driver/wasm_compiler_main.scm)
- [ ] [src/frontends/scheme/](../../src/frontends/scheme/)（CPS / 継続変換パス検討対象）
- [ ] [site/playground.js](../../site/playground.js)
- [ ] [site/playground-worker.js](../../site/playground-worker.js)
- [ ] [tests/backend/test_proteus_compiler_wasm_e2e.sh](../../tests/backend/test_proteus_compiler_wasm_e2e.sh)
- [ ] [1255-fix-playground-wasm-call-cc-import-overwrite-and-toplevel-reentry.md](./closed/1000-1499/1255-fix-playground-wasm-call-cc-import-overwrite-and-toplevel-reentry.md)（関連・VM 側修正済み）

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
- **Wasm32 AOT 経路**: [lib/core/wasm_continuation.scm](../../lib/core/wasm_continuation.scm) は Wasm32 MVP 例外巻き戻しを用いた脱出専用（single-shot / escape-only）`call/cc` として実装されており、`call/cc` が正常リターンすると `(set-car! alive #f)` される。その後に保存済み継続 `k` を呼び出すと `%wasm-cc-reentrant-error`（L65-L68）が未捕捉例外として送出され、最終的に Wasm `unreachable` トラップとなる。また、ネイティブ継続キャプチャ命令自体も [170b_wasm_isel.scm](../../src/backends/wasm/170b_wasm_isel.scm) L1614 で `unreachable`（`#x00`）を出力している。
- **VM 経路（`proteus-lang.org` 公開版）**: ローカル最新では `#1255` により修正・検証済み。公開サイトへの反映（デプロイ）要否を別途確認する。

> （詳細方式設計・トレードオフ整理は `polish-issue` フェーズで確定予定）

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: `proteus-vm.wasm`（Playground「実行」ボタン、ローカル最新 `#1255` 適用版）で実行する。
* **恒久対策 (Permanent Fix)**: （`polish-issue` フェーズで設計確定予定）Wasm32 AOT でも再入可能（multi-shot / 脱出後再開）な `call/cc` を安全に実行可能にするか（CPS / スタックレス状態機械変換・シャドウスタック保存等）、あるいは未対応時の明示エラー提示と UX 整合をどう設計するかを確定し実装する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1265-fix-playground-wasm-aot-reentrant-call-cc`

> （`polish-issue` フェーズで詳細化予定）

1. Wasm32 AOT での再入可能 `call/cc` サポート方式（CPS 変換 / ヒープフレーム化 / シャドウスタック退避等）を評価・決定する。
2. 選択した方式を実装し、例1（大域脱出）および例2（保存・再利用）の双方を `proteus-compiler.wasm` 経由で正しく実行できるようにする。
3. E2E テスト（`tests/backend/test_proteus_compiler_wasm_e2e.sh` / `test_playground_site_e2e` 等）へ回帰ケースを追加する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] 上記サンプルコード（例1: `24`, `0` / 例2: `15`, `110`）が Playground Scheme の「実行」（`proteus-vm.wasm`）および「Wasm 生成」（`proteus-compiler.wasm` → Wasm32 AOT）の両方でエラーなく期待出力を返すこと
- [ ] 既存の `test_proteus_compiler_wasm_e2e`、`test_proteus_vm_wasm_e2e`、`test_playground_r7rs_wasm`、`test_playground_site_e2e` が全件 PASS すること
- [ ] 品質ゲート（`verify_zero_gauche`、`lint_sexpr`、`test_lint_sexpr`、`check_scheme_no_diff`、`verify_pages_site`、`verify_public_claims`、`./bootstrap.sh`）が PASS すること
