---
ID: 1271
種別: Bug
優先度: High
ステータス: Open (New)
---

# [BUG/SEC] Playground Scheme の「R7RS 公式フルテスト (r7rs_tests.scm / VM)」で発生する 19 件の FAIL の修正 (ID: 1271)

## 1. 概要 / Summary
Playground の Scheme モードでサンプル「R7RS 公式フルテスト (`r7rs_tests.scm` / VM)」（`site/playground-assets/r7rs_full_sample.scm`）を `proteus-vm.wasm` 上で実行すると、`rc=0`（トラップなし）で終了するものの、6 セクションにわたって計 **19 件の FAIL**（`991 passed, 19 failed`）が発生する。これらの失敗を解消し、同フルテストが `0 failed`（または環境制約の明示的対処込みで全件 PASS）となるように修正する。

### 再現手順 / Steps to Reproduce
1. Playground を Scheme モードで開き、サンプル「R7RS 公式フルテスト (`r7rs_tests.scm` / VM)」（`r7rs-full`）を選択して「実行」する（または Node.js ハーネスで `site/playground-assets/r7rs_full_sample.scm` を `#!fuel=2000000` 付きで `site/playground-assets/proteus-vm.wasm` 上で実行する）。
2. 出力末尾が `991 passed, 19 failed` となり、以下の 6 セクションで計 19 件の `FAIL:` が発生することを確認する。
   - **4.2 Derived expression types (1 件)**:
     - `FAIL: b exp=9.728 got=9.727997`
   - **4.3 Macros (2 件)**:
     - `FAIL: (bar 1) exp=x got=1`
     - `FAIL: (m k) exp=bound-identifier=? got=free-identifier=?`
   - **6.7 Strings (1 件)**:
     - `FAIL: (let ((s (string #\a #\b #\c))) (string-set! s 1 #\x1f700) s) exp="a🜀c" got="a"`
   - **Read syntax (6 件)**:
     - `FAIL: (%hyg-if (guard (exn (else #t)) (read (open-input-string str)) #f) #t #f) exp=#t got=#f`（不正構文の `read` がエラーを送出しないケース × 5 件）
     - `FAIL: (get-output-string __eval_hyg_out_1634) exp="|+NaN.0abc|" got="+NaN.0abc"`
   - **Numeric syntax (7 件)**:
     - `FAIL: (values __eval_hyg_z_2192) exp=1.0+2i got=1.0+2.0i`
     - `FAIL: (values __eval_hyg_z_2202) exp=1+2.0i got=1.0+2.0i`
     - `FAIL: (values __eval_hyg_z_2262) exp=0.5+3/4i got=0.5+0.75i`
     - `FAIL: (%hyg-if (pair? __eval_hyg_ls_2633) #t #f) exp=#t got=#f`
     - `FAIL: (%hyg-if (pair? __eval_hyg_ls_2743) #t #f) exp=#t got=#f`
     - `FAIL: (%hyg-if (pair? __eval_hyg_ls_2755) #t #f) exp=#t got=#f`
     - `FAIL: (%hyg-if (pair? __eval_hyg_ls_2767) #t #f) exp=#t got=#f`
   - **6.14 System interface (2 件)**:
     - `FAIL: (string? (get-environment-variable "PATH")) exp=#t got=#f`
     - `FAIL: (file-exists? ".") exp=#t got=#f`

### 再現環境 / Environment
- OS / Env: Browser Playground（`proteus-vm.wasm`）および Node.js ローカルハーネス（`examples/export/wasm/proteus-wasm-host.js`）
- File: [site/playground-assets/r7rs_full_sample.scm](../../site/playground-assets/r7rs_full_sample.scm), [site/playground-assets/proteus-vm.wasm](../../site/playground-assets/proteus-vm.wasm)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [eval.scm](../../lib/core/eval.scm)
- [ ] [reader.scm](../../lib/core/reader.scm)
- [ ] [printer.scm](../../lib/core/printer.scm)
- [ ] [flonum.scm](../../lib/core/flonum.scm)
- [ ] [bignum.scm](../../lib/core/bignum.scm)
- [ ] [string.scm](../../lib/core/string.scm)
- [ ] [wasm_stdlib_shims.scm](../../lib/core/wasm_stdlib_shims.scm)
- [ ] [vm_wasm_main.scm](../../src/driver/vm_wasm_main.scm)
- [ ] [proteus-vm.wasm](../../site/playground-assets/proteus-vm.wasm)
- [ ] [r7rs_full_sample.scm](../../site/playground-assets/r7rs_full_sample.scm)
- [ ] [test_playground_r7rs_wasm.sh](../../tests/backend/test_playground_r7rs_wasm.sh)
- [ ] [test_proteus_vm_wasm_e2e.sh](../../tests/backend/test_proteus_vm_wasm_e2e.sh)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
<!-- `polish-issue` フェーズで各 6 カテゴリ（19 件）の具体的な原因を調査・記録する。 -->

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: （`polish-issue` で記述）
* **恒久対策 (Permanent Fix)**: （`polish-issue` で記述）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1271-fix-playground-r7rs-full-vm-failures`

1. （`polish-issue` で 6 カテゴリ別の修正手順を詳細化）

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] `polish-issue` で詳細な完了条件を確定すること
- [ ] `site/playground-assets/r7rs_full_sample.scm` が `proteus-vm.wasm` 上で `0 failed`（または合意した仕様基準を全件クリア）となること
- [ ] 既存の品質ゲート（`test_playground_r7rs_wasm`, `test_proteus_vm_wasm_e2e`, `test_playground_site_e2e`, `verify_zero_gauche`, `lint_sexpr`, `test_lint_sexpr`, `test_r7rs_traceability`, `./bootstrap.sh`）に回帰がないこと
