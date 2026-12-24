---
ID: 1231
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-24
---

# [BUG/SEC] LIR 呼出規約のスタック引数逆順オフセット依存による可変長 7 引数以上データ破損・TCO スタック破壊・9 引数以上暗黙切り捨ての根本修正 (ID: 1231)

## 1. 概要 / Summary
[Issue #1222](1222-add-srfi-146-mapping-dto-adapters-to-srfi-225-dictionaries.md) の検証中に発見された 7 引数可変長呼出のデータ破損を全実行系で詳細調査し、**LIR 呼出規約におけるスタック引数オフセットの逆順依存（呼出側 `num-args` 基準 vs 被呼出側 `num-params` 基準）に起因する 4 件の同根不具合**を根本修正した。

### 修正前の実機再現結果（`develop` `2670f28`）

| ケース | 期待値 | `proteus` | `proteus-vm` | `proteus-cng` | `cng --pure-aot` | AOT ELF |
| --- | --- | --- | --- | --- | --- | --- |
| `(f 'x 1 2 3 4 5 6)`（7 引数） | `(x 1 2 3 4 5 6)` | `(x 1 2 3 4 5 6)` | `(x 1 2 3 4 5 6)` | **`(x 1 2 3 4 5 5)`** | **`(x 1 2 3 4 5 5)`** | **`(x 1 2 3 4 5 5)`** |
| `(f 'x 1 2 3 4 5 6 7 8)`（9 引数） | `(x 1 2 3 4 5 6 7 8)` | `(x 1 2 3 4 5 6 7 8)` | `(x 1 2 3 4 5 6 7 8)` | **`(x 1 2 3 4 5 7 8)`** | **`(x 1 2 3 4 5 7 8)`** | **`(x 1 2 3 4 5 7 8)`** |
| `(g 1 2 3 4 5 6 7)`（全 rest 7 引数） | `(1 2 3 4 5 6 7)` | `(1 2 3 4 5 6 7)` | `(1 2 3 4 5 6 7)` | **`(1 2 3 4 5 6 6)`** | **`(1 2 3 4 5 6 6)`** | **`(1 2 3 4 5 6 6)`** |
| `(mapping comp 'a 1 'b 2 'c 3)` | `((a . 1) (b . 2) (c . 3))` | **`((a . 1) (b . 2) (c . c))`** | **`((a . 1) (b . 2) (c . c))`** | **`((a . 1) (b . 2) (c . c))`** | — | **`((a . 1) (b . 2) (c . c))`** |

- 修正後は全モードで `d7..d12`・`g7/g12`・`c7/c9/c12`・`vtco`・`m7`（`3`）および `proteus-cng` / AOT ELF での `e13`（Fail-Closed `error-object?`）がすべて **PASS** した。

### 再現環境 / Environment
- OS / Env: Linux x86-64 / `develop` (`2670f28`)
- Primary Files: `src/lir/124_lir_call_abi.scm`, `src/lir/130_lir.scm`, `src/frontends/scheme/028_desugar_bindings.scm`
- Reference: [1222-add-srfi-146-mapping-dto-adapters-to-srfi-225-dictionaries.md](1222-add-srfi-146-mapping-dto-adapters-to-srfi-225-dictionaries.md)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [124_lir_call_abi.scm](../../../../src/lir/124_lir_call_abi.scm) — `lir-emit-reverse-stack-args!`・`lir-reorder-stack-args-for-bitmap` 追加、`param-offset` を `(* 8 (- i 5))` 昇順化、`(%variadic-fn . #t)` 時の `num-args > 6` TCO 抑止
- [x] [130_lir.scm](../../../../src/lir/130_lir.scm) — `lir-compile-function` スタック仮引数オフセットを `(* 8 (- i 5))` 昇順化、`(%variadic-fn . uses-num-args?)` 伝達
- [x] [028_desugar_bindings.scm](../../../../src/frontends/scheme/028_desugar_bindings.scm) — `has-rest?` 時最低 `num-params` を `12` に引き上げ（`%apply-list` と整合）、`> num-params` で Fail-Closed エラー送出
- [x] [test_028_desugar_bindings.scm](../../../../tests/passes/test_028_desugar_bindings.scm) — `has-rest?` 12 仮引数＆Fail-Closed エラー検証追加
- [x] [test_124_lir_call_abi.scm](../../../../tests/passes/test_124_lir_call_abi.scm) — 8 引数反転・7/8 引数 TCO 昇順オフセット・可変長 8 引数 TCO 抑止検証追加
- [x] [test_130_lir.scm](../../../../tests/passes/test_130_lir.scm) — Group 11 昇順スタック仮引数オフセット検証追加
- [x] [test_srfi_225.scm](../../../../tests/srfi/test_srfi_225.scm) — 7 引数 `(mapping ...)` / `(hashmap ...)` 直接呼出追加（**`171/171`**）
- [x] [test_r7rs_aot_regressions.scm](../../../../tests/r7rs/test_r7rs_aot_regressions.scm) — Section 13 `#1231` 追加（Pure-AOT 回帰 **PASS**）
- [x] `bin/proteus-boot` および公開ハッシュ台帳 4 ファイル（`README.md`, `SECURITY.md`, `benchmarks/VERIFIED_MANIFEST.md`, `site/index.html`）同期

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis
- 呼出側（`124_lir_call_abi.scm`）が `[callee_sp + 8 * (num-args - i)]` に配置する一方、被呼出側（`130_lir.scm`）が `[callee_sp + 8 * (num-params - i)]` を参照していたため、可変長関数（`num-params = 8`）で `7` 引数時に `arg5` 混入、`9+` 引数時に `arg6` 消失・左シフト・切捨てが発生した。
- 可変長関数からの `num-args == num-params` 末尾呼出が TCO 対象となり、呼出元スタックフレーム破壊（CWE-787）のリスクがあった。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: `tests/srfi/test_srfi_225.scm` で `alist->mapping` / `alist->hashmap` により回避。
* **恒久対策 (Permanent Fix)**: LIR スタック引数オフセットを昇順 **`[callee_sp + 8 * (i - 5)]`** へ統一し、可変長 `num-args > 6` TCO を抑止、`has-rest?` を 12 引数対応＆超過時 Fail-Closed 化した。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1231-fix-cng-aot-variadic-7plus-args-overwrite`

1. `src/lir/130_lir.scm` 昇順仮引数オフセット化＆`%variadic-fn` 伝達。
2. `src/lir/124_lir_call_abi.scm` インプレース反転・ビットマップ整合・TCO 昇順化＆可変長保護。
3. `src/frontends/scheme/028_desugar_bindings.scm` `has-rest?` 12 引数対応＆超過時 Fail-Closed。
4. 単体・SRFI 225・Pure-AOT 回帰テスト追加。
5. `./bootstrap.sh`（ABI 移行不動点）・全リビルド・`sync_public_claims`・全品質ゲート検証。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 7/8/9/10/12 引数の可変長直接呼出・クロージャ呼出・固定 8/10 引数呼出・TCO 呼出・`(mapping comp 'a 1 'b 2 'c 3)`・可変長内から 8 引数末尾呼出が全実行モードで正常動作すること
- [x] 13 引数以上の可変長呼出（AOT/CNG コンパイル済み経路）が Fail-Closed エラーを送出すること
- [x] `test_passes`（`1082/1082` + `159/159`）・`test_srfi_225`（`171/171`）・`test_srfi_extended`（`21/21`）・`test_r7rs_aot`（`923/923` + Section 13）・`test_c`（`143/143`, `-Werror`）がすべて PASS すること
- [x] `check_scheme_no_diff`（0 diff）・`./bootstrap.sh`（`stage2-modular == stage3-modular`）・`sync_public_claims` & `verify_public_claims`・`verify_zero_gauche`・`lint_sexpr`・`test_lint_sexpr`・`test_r7rs_traceability`・`test_fast`・`test_verify_regression`（`73/73`）・`verify_pages`・`bash .githooks/pre-commit` がすべて PASS すること

---

## 7. 検証結果 / Verification Results
- **全モード実機検証**: `proteus`, `--no-jit`, `proteus-vm`, `proteus-cng`, AOT ELF（`build/lib_cache` 再ビルド後）で `d7..d12` / `g7/g12` / `c7/c9/c12` / `vtco` / `m7=3` が全 PASS、AOT/CNG で `e13=ok` — **PASS**
- **回帰テスト**:
  - `test_all_passes` (39 suites): **1082 passed, 0 failed** / `test_passes`: **159 passed, 0 failed**
  - `test_srfi_225` (`proteus` / `proteus-vm`): **171 passed, 0 failed**
  - `test_srfi_extended`: **21/21 PASS**（6 interpreter modes + AOT ELF）
  - `test_r7rs_aot`: **923/923 PASS** (`13.71s`) + Pure-AOT Regression Suite (incl. `#1231` Section 13) **PASS**
  - `test_c` (Portable C backend, `-Wall -Wextra -Werror`): **143/143 PASS**
- **3 段階ブートストラップ不動点**:
  - `./bootstrap.sh`: **PASS**（全 14 モジュール + `proteus_kernel_stdlib (.s/.o)` + 最終 ELF ビット完全一致、`stage2-modular == stage3-modular`）
  - `bin/proteus-boot`: SHA-256 `745cba3e08247c324030d00d63761b46b95c21b5c0c733285785561a001a468f`, **`10,849,520 B`**
- **品質ゲート**:
  - `verify_zero_gauche` / `lint_sexpr` (`659` files) / `test_lint_sexpr` (`27/27`) / `test_r7rs_traceability` (`196 .sld` + `84 .scm`): **PASS**
  - `check_scheme_no_diff`: **0 diff lines** (`baseline=2670f28`)
  - `sync_public_claims` / `verify_public_claims` / `test_fast` / `test_verify_regression` (`73/73`) / `verify_pages`: **PASS**
