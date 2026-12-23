---
ID: 1214
種別: Bug
優先度: Medium
ステータス: Open (New)
---

# [BUG/SEC] CNG および eval_in_language 間の SRFI 89/188/212 フォールバック構文リスト不整合の修正 (ID: 1214)

## 1. 概要 / Summary
実行エンジン間の動的マクロ／フォールバック構文判定リストに以下の登録漏れがある。

- `src/driver/compile_and_go.scm`（`*cng-ssot-fallback-syms*`, L89）に `lambda*`・`define*`（SRFI 89）が未登録（`jit.scm`・`bytecode_compiler.scm`・`eval_in_language.scm` には登録済み）。
- `src/core/eval_in_language.scm`（`%case-a-expr-has-dynamic-macro?`, L4758）のネスト式判定に `splicing-let-syntax`・`splicing-letrec-syntax`（SRFI 188）・`alias`（SRFI 212）が未登録（トップレベル判定 L4782 には登録済み）。

### 再現手順 / Steps to Reproduce
1. `src/driver/compile_and_go.scm` L89 の `*cng-ssot-fallback-syms*` を確認し、`lambda*` / `define*` が含まれないことを確認する。
2. `src/core/eval_in_language.scm` L4758 の `%case-a-expr-has-dynamic-macro?` を確認し、`splicing-let-syntax` / `splicing-letrec-syntax` / `alias` が含まれないことを確認する。

### 再現環境 / Environment
- OS / Env: Linux x86-64 / `develop` (`b49a8ff`)
- File: `src/driver/compile_and_go.scm`, `src/core/eval_in_language.scm`

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [compile_and_go.scm](../../src/driver/compile_and_go.scm)
- [ ] [eval_in_language.scm](../../src/core/eval_in_language.scm)
- [ ] [jit.scm](../../src/driver/jit.scm)
- [ ] [bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm)
- [ ] [test_srfi_89.scm](../../tests/srfi/test_srfi_89.scm)
- [ ] [test_srfi_188.scm](../../tests/srfi/test_srfi_188.scm)
- [ ] [test_srfi_212.scm](../../tests/srfi/test_srfi_212.scm)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
<!-- `/polish-issue` フェーズで詳細化 -->

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: （`/polish-issue` フェーズで詳細化）
* **恒久対策 (Permanent Fix)**: （`/polish-issue` フェーズで詳細化）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1214-align-engine-fallback-syntax-lists`

1. （`/polish-issue` フェーズで詳細化）

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] `*cng-ssot-fallback-syms*` に `lambda*` / `define*` が登録されていること
- [ ] `%case-a-expr-has-dynamic-macro?` に `splicing-let-syntax` / `splicing-letrec-syntax` / `alias` が登録されていること
- [ ] `test_srfi_89.scm` / `test_srfi_188.scm` / `test_srfi_212.scm`（およびネスト式ケース）が全実行系で PASS すること
