---
ID: 1211
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-23
---

# [BUG/SEC] (import (srfi 179)) の未定義エクスポートエラーおよび CNG / AOT セグメンテーション違反の修正 (ID: 1211)

## 1. 概要 / Summary
`(import (srfi 179))` を使用したコードが全 4 実行系で動作しなかった不具合（VM / JIT: 未定義エクスポートエラー、CNG / AOT: Segmentation fault）を修正した。

- 変更前:
  - `proteus-vm` / `proteus` (JIT): `ERROR: define-library: exported identifier is not defined (srfi 179)`
  - `proteus-cng` / `proteus build` (AOT): **Segmentation fault**
- 変更後:
  - VM / JIT / CNG（デフォルト・`-X frozen-modules=off`）/ AOT の全経路で正常動作（`SRFI 179: 52 passed, 0 failed`）。

> **スコープ境界**: `lib/core/array.scm` を `PROTEUS_LARGE_LIBS` / `INTERP_LARGE_LIBS` から外す常駐ポリシー統一は [1218-unify-srfi-library-packaging-policy-and-lint-discovery.md](../../1218-unify-srfi-library-packaging-policy-and-lint-discovery.md) で扱う。

### 再現手順 / Steps to Reproduce
1. `./bin/proteus-vm -e '(import (srfi 179)) (display (interval-volume (make-interval (vector 2 3)))) (newline)'` → `6` を出力（修正前は未定義エクスポートエラー）
2. `./bin/proteus -e '(import (srfi 179)) (display (interval-volume (make-interval (vector 2 3)))) (newline)'` → `6` を出力
3. `./bin/proteus-cng -e '(import (srfi 179)) (display (interval-volume (make-interval (vector 2 3)))) (newline)'` および AOT 実行 → `6` を出力（修正前は Segfault）

### 再現環境 / Environment
- OS / Env: Linux x86-64 / `fix/1210-sync-proteus-boot-seed-and-public-claims` (`458bc30`) / `develop` (`b49a8ff`)
- File: `lib/srfi/179.sld`, `lib/core/array.scm`, `tests/srfi/test_srfi_179.scm`

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files

### 変更対象
- [x] [179.sld](../../../../lib/srfi/179.sld)（`(include "../core/array.scm")` を追記）
- [x] [test_srfi_179.scm](../../../../tests/srfi/test_srfi_179.scm)（`(import (scheme base) (scheme write) (scheme process-context) (srfi 179))` を追加し、未テスト公開手続き 13 種を追加：33 → 52 チェック）
- [x] [array.scm](../../../../lib/core/array.scm)（変更不要；拡充テスト 52/52 PASS、66 エクスポート全件定義済み）

### 参照のみ（変更不要）
- [178.sld](../../../../lib/srfi/178.sld)（外部 `.sld`＋`(include "../core/bitvector.scm")` の動作実績リファレンス）
- [test_srfi_178.scm](../../../../tests/srfi/test_srfi_178.scm)（`(import ...)` ヘッダ書式リファレンス）
- [eval.scm](../../../../lib/core/eval.scm)（L1952, L2021: `define-library` エクスポート定義検証）
- [010_library.scm](../../../../src/frontends/scheme/010_library.scm)（L750–L763: `instantiate-library-with-imports` の未定義エクスポート時フォールバック）

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis

1. **`lib/srfi/179.sld` の `(include "../core/array.scm")` 欠落**:
   `lib/srfi/179.sld` は 66 個の識別子を `export` し `(import (scheme base))` を宣言しているが、ライブラリ本体が空であった。一方、`lib/core/array.scm` には 78 個のトップレベル `define` があり、`179.sld` の 66 エクスポートすべてが欠落なく定義済み（`(scheme base)` のみ依存）。
2. **実行系ごとの障害形態の違い**:
   - **`proteus-vm` / `proteus` (JIT)**: [eval.scm](../../../../lib/core/eval.scm)（L1952, L2021）が空の `lib-env` に対してエクスポート存在チェックを行い、`define-library: exported identifier is not defined (srfi 179)` を送出する。
   - **`proteus-cng` / `proteus build` (AOT)**: [010_library.scm](../../../../src/frontends/scheme/010_library.scm)（L750–L763）は未定義エクスポートを名前空間なし（`internal-orig`）へフォールバックさせる。`array.scm` は `PROTEUS_LARGE_LIBS` 側で `proteus_stdlib_gc.o` に含まれないため、AOT / CNG 経路で未初期化・無効スロットを呼び出し **Segmentation fault** に至った。
3. **既存テストで見逃された理由**:
   `tests/srfi/test_srfi_179.scm` が `(import (srfi 179))` を記述しておらず、`lib/core/array.scm` を直結した状態でしか実行されていなかった。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix
* **暫定対処 (Workaround)**: 不要（2 ファイルの直接修正で解消）。
* **恒久対策 (Permanent Fix)**: `lib/srfi/179.sld` に `(include "../core/array.scm")` を追記し、`tests/srfi/test_srfi_179.scm` を標準 R7RS の `(import ... (srfi 179))` 経由で全 4 実行系（VM / JIT / CNG / AOT）で検証した。CI 編入および `PROTEUS_LARGE_LIBS` 重複整理はそれぞれ [1216-wire-new-srfi-tests-wasm-e2e-and-parity-checks-into-ci-and-gates.md](../../1216-wire-new-srfi-tests-wasm-e2e-and-parity-checks-into-ci-and-gates.md)・[1218-unify-srfi-library-packaging-policy-and-lint-discovery.md](../../1218-unify-srfi-library-packaging-policy-and-lint-discovery.md) で管理する。

---

## 5. 実装方針 / Implementation Plan
Target Branch: `fix/1211-fix-srfi-179-library-import-and-segfault`

1. `fix/1211-fix-srfi-179-library-import-and-segfault` を `458bc30` から作成した。
2. `lib/srfi/179.sld` の `(import (scheme base))` 直後に `(include "../core/array.scm")` を追加した。
3. `tests/srfi/test_srfi_179.scm` 先頭に `(import (scheme base) (scheme write) (scheme process-context) (srfi 179))` を追加し、未検証だった公開 API（`interval-lower-bounds->vector`, `interval-upper-bounds->vector`, `interval-dilate`, `interval-scale` [exact/ceil], `storage-class?`, `specialized-array-default-safe?`, `specialized-array-default-mutable?`, `array-copy`, `array-assign!`, `array-fold-right`, `array->vector`, `vector->array`, `array-for-each`）の検証を追加した（計 52 チェック）。
4. **検証結果（2026-12-23）**:
   - `tests/srfi/test_srfi_179.scm`:
     - VM (`./bin/proteus-vm`): `SRFI 179: 52 passed, 0 failed`
     - JIT (`./bin/proteus`): `SRFI 179: 52 passed, 0 failed`
     - CNG (`./bin/proteus-cng`): `SRFI 179: 52 passed, 0 failed`
     - AOT (`./bin/proteus build`): `SRFI 179: 52 passed, 0 failed`
   - 再現ワンライナー（`(import (srfi 179)) (display (interval-volume (make-interval (vector 2 3)))) (newline)`）:
     - VM / JIT / CNG (default) / CNG (`-X frozen-modules=off`) / AOT: 全 5 経路で `6` 出力・終了コード 0
   - `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`: PASS（552 ファイル balanced、27/27、195 `.sld` + 84 `.scm` 100% PASS）
   - `bash .githooks/pre-commit`: `[PASS] Pre-commit gates passed.`
   - `make check_scheme_no_diff`: `[PASS] check_scheme_no_diff: 0 diff lines across 2 Scheme suites (baseline=458bc30).`

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `lib/srfi/179.sld` に `(include "../core/array.scm")` が追加されていること
- [x] `tests/srfi/test_srfi_179.scm` が `(import (scheme base) (scheme write) (scheme process-context) (srfi 179))` を経由して実行され、拡充チェックを含め `0 failed` であること（52/52 PASS）
- [x] `proteus-vm` / `proteus` / `proteus-cng`（デフォルトおよび `-X frozen-modules=off`）/ `proteus build` (AOT) の全経路でテスト・再現ワンライナーが `6` 出力・終了コード 0 で PASS すること（Segfault / 未定義エクスポートエラー 0 件）
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability`、`bash .githooks/pre-commit`、`make check_scheme_no_diff` がすべて PASS すること
