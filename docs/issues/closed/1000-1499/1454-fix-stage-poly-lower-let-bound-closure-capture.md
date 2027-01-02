---
ID: 1454
種別: Bug
優先度: High
ステータス: Closed
---

# [BUG/SEC] stage-poly-lower における let 束縛変数のクロージャ捕獲 unbound-variable 不具合修正 (ID: 1454)

## 1. 概要 / Summary
Issue #1369 にて [test_quadruple_futamura_oracle.scm](../../../../tests/workbench/test_quadruple_futamura_oracle.scm) のケース `1.12` を検証した際、`lambda` 束縛のカリー化クロージャ `(let ((make-adder (lambda (k) (lambda (x) (+ x k))))) ((make-adder 10) (stage-later 32)))` は全 4 系統で `42` に一致する一方、`let` 束縛を `lambda` が直接捕獲する形式（および高階コールバック渡し）では `Case-A` / `Case-C` が `CSP-099 (unbound-variable k)` で失敗していた。

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [eval_in_language.scm](../../../../src/core/eval_in_language.scm)（`%stage-extend-env-lambda-params`・`eval-in-stage` `lambda` 分岐）
- [x] [test_quadruple_futamura_oracle.scm](../../../../tests/workbench/test_quadruple_futamura_oracle.scm)（`1.20`–`1.25` 追加）
- [x] [test_case_c_offline_futamura_cogen.scm](../../../../tests/workbench/test_case_c_offline_futamura_cogen.scm)（`5.5a`/`5.5b` 追加）
- [x] [test_futamura_triad_security.scm](../../../../tests/workbench/test_futamura_triad_security.scm)（`1.2d`/`1.2e` CWE-94/95 追加）
- [x] [test_cogen_fixpoint.sh](../../../../tests/workbench/test_cogen_fixpoint.sh)（AOT パリティ `aot_1_20_let_closure` / `aot_1_22_shadow` 追加）

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
- [eval_in_language.scm](../../../../src/core/eval_in_language.scm) の `eval-in-stage` における `(eq? head 'lambda)` 分岐が、`now-d?` が `#f`（`Later` / `stage-poly-lower` モード）のときに **`lbody` を `env` 下で再帰降格せず `(make-dynamic-val 'procedure expr #f #f)` をそのまま返していた**。
- 一方、`eval-in-stage-let` は純粋静的 `let` 束縛（例：`k = 10`）を `curr-env` へ束縛するだけで残差 `let` を出力しないため、`lambda` 本体の `k` が未置換のまま残り、後段 `eval-residual-anf-expr` で `CSP-099 (unbound-variable k)` が発生していた。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: 不要（恒久対策完了）。
* **恒久対策 (Permanent Fix)**:
  1. `%stage-extend-env-lambda-params` を追加し、通常リスト `(a b)`・ドット付き可変長 `(a . rest)`・単一シンボル `args` の全仮引数を `(make-dynamic-val 'any p #f #f)` として `env` へシャドーイング拡張。
  2. `eval-in-stage` の `(eq? head 'lambda)` 分岐（`Later` モード）で `lbody` を `fn-env` 下で再帰降格し、`eval-in-stage` および `stage-sv->residual-expr` 双方の `stage-csp-error?` を Fail-Closed で伝播（CWE-94/95 CSP 境界維持）。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1454-stage-poly-lower-let-closure-capture`

1. [x] `%stage-extend-env-lambda-params` ヘルパ追加および `eval-in-stage` `lambda` 分岐修正。
2. [x] `test_quadruple_futamura_oracle.scm`（`1.20`–`1.25`）・`test_case_c_offline_futamura_cogen.scm`（`5.5a`/`5.5b`）・`test_futamura_triad_security.scm`（`1.2d`/`1.2e`）・`test_cogen_fixpoint.sh`（AOT パリティ 2 件）に回帰テスト追加。
3. [x] 3 段階 `./bootstrap.sh`、`make -j4 jit cng vm`、`make sync_public_claims`、全品質ゲート検証。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `let` 束縛直接捕獲・高階コールバック・仮引数シャドーイング・`let*` 捕獲・動的 `let` 捕獲・`lambda` 内 `stage-now` が全 4 系統および AOT パリティ（`USE_GOSH=0 make test_cogen_fixpoint`）で 100% PASS
- [x] `make test_futamura_triad_security`（**28/28**）・`make test_quadruple_futamura_oracle`（**224/224**）・`make test_case_c_offline_futamura_cogen`（**60/60**）・`make test_stage_poly_lower`・`make test_eval_in_stage` 全 PASS
- [x] 3 段階 `./bootstrap.sh`（Stage 0a **0 violations**, Stage 0b **PASS**, Stage 0c **83/83**, 全 18 モジュール＋`proteus_kernel_stdlib`＋最終 ELF `stage2 == stage3` SHA-256 `7f6b8d4c48f254808ae6607e21388e36214246c10ff385dc8bc1d2794d7e2168`, `16,324,976 B`）＋ `make -j4 jit cng vm` ＋ `SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: **0 diff**）＋ `make test_verify_regression`（**73/73**）＋ `make verify_public_claims` ＋ `bash .githooks/pre-commit` 全 PASS

---

## 7. 実装結果 / Verification Summary
- **`bin/proteus-boot` SHA-256**: `7f6b8d4c48f254808ae6607e21388e36214246c10ff385dc8bc1d2794d7e2168` (`16,324,976 B`)
- **`test_quadruple_futamura_oracle`**: **224/224 PASS**（`1.1`–`1.25` 全 4 系統一致）
- **`test_case_c_offline_futamura_cogen`**: **60/60 PASS**（`lambda` 内 `stage-now` Tower Collapse 含む）
- **`test_futamura_triad_security`**: **28/28 PASS**（`Later` `lambda` 内の生ホストクロージャ捕獲を CWE-94/95 Fail-Closed 拒否）
- **`check_scheme_no_diff`**: `0 diff lines` (`baseline=c8b1891`)
