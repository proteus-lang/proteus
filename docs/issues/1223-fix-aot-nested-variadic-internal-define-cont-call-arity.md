---
ID: 1223
種別: Bug
優先度: Medium
ステータス: Open (New)
---

# [BUG/SEC] AOT コンパイラのネスト内部可変長 define における %cont-call: アリティ不一致の根本修正 (ID: 1223)

## 1. 概要 / Summary
Issue #1174（SRFI 89）クローズ記録に記載されている既存 AOT コンパイラ制限として、ネストした内部 `define` が可変長引数（例: `(define (outer x) (define (inner . args) ...) (inner))`）となる場合に `%cont-call:` アリティ不一致が発生する。現在は `lib/core/opt_params.scm` 側の固定アリティ高速パスで `define*` のケースのみ回避している状態であり、コンパイラ本体での根本修正が必要である。

### 再現手順 / Steps to Reproduce
1. ネストした内部可変長 `define`（例: `(define (outer x) (define (inner . args) args) (inner))`）を含む Scheme ソースを作成する。
2. `./bin/proteus build` で AOT コンパイルし実行する。
3. `%cont-call:` のアリティ不一致が発生することを確認する。

### 再現環境 / Environment
- OS / Env: Linux x86-64 / `develop` (`b49a8ff`)
- File: `src/frontends/scheme/100_contify.scm`, `src/frontends/scheme/110_closure_convert.scm`, `src/lir/124_lir_call_abi.scm`, `lib/core/opt_params.scm`
- Reference: [closed/1000-1499/1174-implement-srfi-89-optional-positional-and-named-parameters.md](closed/1000-1499/1174-implement-srfi-89-optional-positional-and-named-parameters.md)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [100_contify.scm](../../src/frontends/scheme/100_contify.scm)
- [ ] [110_closure_convert.scm](../../src/frontends/scheme/110_closure_convert.scm)
- [ ] [124_lir_call_abi.scm](../../src/lir/124_lir_call_abi.scm)
- [ ] [opt_params.scm](../../lib/core/opt_params.scm)
- [ ] [test_srfi_89.scm](../../tests/srfi/test_srfi_89.scm)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
<!-- `/polish-issue` フェーズで詳細化 -->

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: （`/polish-issue` フェーズで詳細化）
* **恒久対策 (Permanent Fix)**: （`/polish-issue` フェーズで詳細化）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1223-fix-aot-nested-variadic-internal-define-arity`

1. （`/polish-issue` フェーズで詳細化）

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] ネスト内部可変長 `define` が AOT コンパイルで `%cont-call:` アリティ不一致なく正しく動作すること
- [ ] 回帰テストが追加され、`test_r7rs_aot`・`check_scheme_no_diff`・`./bootstrap.sh`（`stage2 == stage3`）が PASS すること
