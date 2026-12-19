---
ID: 1177
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-19
---

# [BUG/SEC] SRFI 252 致命的バグ修正・SRFI 64 ランナー整合・(import (srfi 252)) ロード破綻修復および CI 編入 (ID: 1177)

## 1. 概要 / Summary

SA・ST・AU による SRFI 252（[`lib/srfi/252.sld`](../../../../lib/srfi/252.sld) / [`lib/core/property.scm`](../../../../lib/core/property.scm)）の精査監査（AU 判定: **不適正 / Adverse Opinion**）により確認された Phase P0 致命的欠陥を修正し、`(import (srfi 252))` の全 6 実行経路復旧・SRFI 64 整合性回復・CI 編入および準拠表の実態同期を完了した。

1. **`test-property-error-type` の Fail-Open バグ・型述語未対応**: 正常返却時の `'error-type` FAIL 化および `(procedure? expected-type)` 述語呼び出し対応。
2. **SRFI 64 テストランナー状態破壊・二重加算**: 非公開 `%test-*` 直接呼び出しと手動 `test-runner-*-count!` 加算を全廃し、公開 API（`test-runner-current`, `test-assert`, `test-skip`, `test-expect-fail`, `test-result-set!`）＋自己解除 `armed` ペアパターンへ移行。`test-property-expect-fail` の全入力失敗意味論（全失敗→`xfail`/`#t`、1 回でも真値→`xpass`/`#f`）も修正。
3. **`(import (srfi 252))` の全実行モードロード破綻**: [`lib/srfi/252.sld`](../../../../lib/srfi/252.sld) の不足インポート補完（`exact->inexact` → `inexact` 含む）、[`mk/build.mk`](../../../../mk/build.mk)・[`lib/core/eval.scm`](../../../../lib/core/eval.scm)・[`lib/core/stdlib_macros.scm`](../../../../lib/core/stdlib_macros.scm)・[`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm)・[`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm) への `(srfi 64)` / `(srfi 252)` 統合により、5 インタプリタモード + AOT ELF 全経路で完全動作。
4. **`exact-integer-generator` の `[low, high]` 範囲逸脱**: エッジケース候補 `(list 0 1 -1 lo hi)` を `[lo, hi]` 内に厳密フィルタ。
5. **有限 SRFI 158 ジェネレータの `eof-object?` 未検査と `runs <= 0` の Vacuous Truth**: 複合生成器での EOF 伝播および実行エンジンの Fail-Closed 契約エラー送出（`test-assert` 内部 `guard` を越えたセンチネル再送出）、`procedure?` / 真リスト / 正の正確整数 `runs` 検証を追加。
6. **CI 孤立と準拠表の過大評価**: `test_srfi_252`（AOT stdlib + 5 インタプリタ + AOT ELF import）および `test_mix_equation_property` を [`mk/test_suites.mk`](../../../../mk/test_suites.mk) の `TEST_PARALLEL_TARGETS` に編入し、[`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md) を `△` へ、[`docs/guide_testing.md`](../../../guide_testing.md) のパス表記と仕様範囲を実態同期。

### 再現手順 / Steps to Reproduce
1. `bin/proteus --mode=eval -e '(import (scheme base) (srfi 252)) (display (property-random-seed-get)) (newline)'` → 修正前は `unbound variable: box`
2. `bin/proteus-vm -e '(import (scheme base) (srfi 252)) (display (property-random-seed-get)) (newline)'` → 修正前は `circular library dependency detected (CWE-400)`
3. 有効な SRFI 64 `test-begin` ブロック内で `test-property` を 2 件実行 → 修正前は `pass-count=4, total-count=2`、`test-property-expect-fail` で `xpass` 反転、`test-property-error-type` で非例外返却が誤 PASS

### 再現環境 / Environment
- OS / Env: Linux (Proteus 実行環境: `bin/proteus`, `--no-jit`, `--mode=eval`, `bin/proteus-cng`, `bin/proteus-vm`, AOT ELF)
- File: [`lib/srfi/252.sld`](../../../../lib/srfi/252.sld), [`lib/core/property.scm`](../../../../lib/core/property.scm), [`lib/core/test.scm`](../../../../lib/core/test.scm), [`lib/srfi/64.sld`](../../../../lib/srfi/64.sld)
- 関連 Issue: [Issue #821（初期実装）](../0500-0999/821-implement-srfi-252-property-based-testing-library.md)、後続 [Issue #1178（SRFI 252 公式全 31 エクスポート完全準拠化）](../../1178-complete-srfi-252-full-compliance-and-srfi194-integration.md)

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [`lib/srfi/252.sld`](../../../../lib/srfi/252.sld)
- [x] [`lib/core/property.scm`](../../../../lib/core/property.scm)
- [x] [`lib/core/test.scm`](../../../../lib/core/test.scm)
- [x] [`lib/core/stdlib_macros.scm`](../../../../lib/core/stdlib_macros.scm)（AOT ELF 用 SRFI 64 欠落マクロ 8 種補完: `test-group`, `test-group-with-cleanup`, `test-with-runner`, `test-match-nth`, `test-match-all`, `test-match-any`, `test-skip`, `test-expect-fail`）
- [x] [`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm)
- [x] [`lib/core/eval.scm`](../../../../lib/core/eval.scm)
- [x] [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm)
- [x] [`mk/build.mk`](../../../../mk/build.mk)
- [x] [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)
- [x] [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk)
- [x] [`mk/test_suites.mk`](../../../../mk/test_suites.mk)
- [x] [`tests/srfi/test_srfi_252.scm`](../../../../tests/srfi/test_srfi_252.scm)
- [x] [`tests/srfi/test_srfi_252_import.scm`](../../../../tests/srfi/test_srfi_252_import.scm)（新規作成: 5 インタプリタモード + AOT ELF の `(import (srfi 252))` 検証）
- [x] [`tests/workbench/test_mix_equation_property.scm`](../../../../tests/workbench/test_mix_equation_property.scm)（回帰確認・CI 編入）
- [x] [`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md)
- [x] [`docs/guide_testing.md`](../../../guide_testing.md)

---

## 3. 根本原因分析 (RCA) / Root Cause Analysis

1. **例外型チェックの意味論欠落（`lib/core/property.scm` 309–326, 357–359 行目）**: 正常返却分岐で `'error-type` を検査漏れし、例外照合も `equal?` のみで `(procedure? expected-type)` 非対応だった。
2. **SRFI 64 非公開内部手続きとの密結合・状態遷移衝突（`lib/core/property.scm` vs `lib/core/test.scm`）**: 手動カウンタ加算と `%test-on-test-end` / `%test-report-result` の誤用により PASS/FAIL 二重加算・SKIP 誤加算・XFAIL↔XPASS 反転・外側 `test-skip` 無視が発生していた。
3. **モジュール境界宣言・ビルド登録・AOT 焼き込み状態の 3 層不整合**: `lib/srfi/252.sld` のインポート欠落、インタプリタ結合・登録漏れ、AOT `aot-stdlib-baked-library-name?` 漏れ、および `lib/core/stdlib_macros.scm` の SRFI 64 マクロ 8 種欠落。
4. **契約検証・境界検査の欠落**: `exact-integer-generator` の `[low, high]` 外注入、有限ジェネレータ `eof-object?` 未検査、`runs <= 0` Vacuous Truth。
5. **検証経路の盲点と CI 未編入**: `test_srfi_252` が直結ビルドのみで `.sld` を経由せず、カウンタ・負例・11 API が未テスト、`TEST_PARALLEL_TARGETS` にも未登録だった。

---

## 4. 暫定対処と恒久対策 / Workaround & Permanent Fix

* **恒久対策 (Permanent Fix)**: 致命的バグ 5 件を根治し、[`lib/srfi/252.sld`](../../../../lib/srfi/252.sld) の依存宣言・`(srfi 64)` 公開 API 連携・5 インタプリタモード + AOT ELF 登録を正規化した上で、`test_srfi_252_import` および厳密アサーション付き `test_srfi_252` を CI に編入した。

### セキュリティ・堅牢性要件 (Fail-Closed / CWE 対策)
- **CWE-754 / CWE-391（Fail-Open 排除）**: `test-property-error-type` の非例外返却 FAIL 化、`runs > 0`（正の正確整数）・`procedure?`・真リスト検証、有限ジェネレータ枯渇のセンチネル伝播を実装。
- **CWE-400（ライブラリロード循環・リソース異常防止）**: `(import (srfi 252))` の動的ロード失敗・循環依存誤検知を解消し、`test-group` の `#f` ランナーガードを追加。

---

## 5. 実装方針 / Implementation Plan

Target Branch: `fix/1177-fix-srfi-252-critical-bugs-srfi64-integration-and-import`

1. [`lib/core/test.scm`](../../../../lib/core/test.scm): `test-group` の `#f` ランナー自動初期化ガードと、エクスポート用マクロから参照する手続きヘルパー（`%srfi64-assert!`, `%srfi64-comp2!`, `%srfi64-error!`, `%srfi64-skip!`, `%srfi64-expect-fail!`, `%srfi64-group!`）を追加。
2. [`lib/core/property.scm`](../../../../lib/core/property.scm): `inexact` 化、範囲フィルタ、EOF 伝播・検出、Fail-Closed 引数検証、`error-type` 述語/非例外 FAIL、`expect-fail` 全入力失敗、SRFI 64 公開 API＋`armed` パターン移行。
3. [`lib/srfi/252.sld`](../../../../lib/srfi/252.sld): `(scheme base) (scheme case-lambda) (scheme complex) (scheme write) (srfi 64) (srfi 111) (srfi 151)` を明示インポート。
4. [`mk/build.mk`](../../../../mk/build.mk)・[`lib/core/eval.scm`](../../../../lib/core/eval.scm)・[`lib/core/stdlib_macros.scm`](../../../../lib/core/stdlib_macros.scm)・[`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm)・[`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm): 5 インタプリタモード + AOT ELF で `(srfi 64)` / `(srfi 252)` を統合。
5. テスト拡充（[`tests/srfi/test_srfi_252.scm`](../../../../tests/srfi/test_srfi_252.scm) / [`tests/srfi/test_srfi_252_import.scm`](../../../../tests/srfi/test_srfi_252_import.scm)）・CI 編入・ドキュメント実態同期。

---

## 6. 検証結果 / Verification Results

| ゲート / テスト | コマンド | 結果 |
| :--- | :--- | :--- |
| Static / Lint / Traceability | `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability` | **PASS**（502 ファイル・`lint_sexpr` 27/27・165 `.sld`・63 `.scm`） |
| Pre-Commit Hook | `bash .githooks/pre-commit` | **PASS**（残留記述 0） |
| 3-Stage Bootstrap | `./bootstrap.sh` | **PASS**（`stage2-modular == stage3-modular` SHA-256: `f0b25f2f5ae88c028510c83a950c9ab10c0615adb1575f60e14687a9406ec5f8`、`proteus_stdlib.o`: `895916157ecd96144305f41abf6af8e612a1a5ed4f7ce328ab6e671a014fc60e`、全 14 モジュール完全一致） |
| Unified Runtimes Build | `make -j4 jit cng vm` | **PASS**（`bin/proteus`, `bin/proteus-cng`, `bin/proteus-vm`） |
| SRFI 64 | `make test_srfi_64` | **PASS**（31/31: 28 passed, 1 expected failures, 2 skipped） |
| Mix Equation PBT (#1049) | `make test_mix_equation_property` | **PASS**（6 passed / Total: 6 — 二重計上・XPASS 誤判定解消確認） |
| SRFI 252 (6 経路) | `make test_srfi_252` | **PASS**（AOT stdlib: `pass=3, fail=2, skip=2, xfail=2, xpass=1` 厳密一致、`srfi-252-integrated-suite: 2 passed / Total: 2`、`./bin/proteus`, `./bin/proteus --no-jit`, `./bin/proteus --mode=eval`, `./bin/proteus-cng`, `./bin/proteus-vm`, AOT ELF 全 6 経路 `PASS`） |
| SRFI 144 回帰確認 | `make test_srfi_144` | **PASS**（225/225 + 5 インタプリタモード + AOT ELF） |
| Scheme Codegen No-Diff | `make check_scheme_no_diff` | **PASS**（0 diff lines, baseline=`19baf30`） |
| Fast Suite & Regression | `make test_fast` / `make test_verify_regression` | **PASS**（73/73 assertions） |

---

## 7. 完了条件 / Success Criteria (DoD)

- [x] `test-property-error-type` が正常復帰時に必ず FAIL し、かつ `(procedure? error-type)` 述語呼び出し・述語不一致 FAIL に対応していること
- [x] SRFI 64 統合下で PASS / FAIL / SKIP / XFAIL / XPASS / `total-count` が二重加算・状態反転なく厳密一致し、外側の `test-skip` / `test-expect-fail` が機能すること
- [x] `test-property-expect-fail` が全試行失敗で `xfail` (`#t`)、1 回でも真値返却で `xpass` (`#f`) となること
- [x] `exact-integer-generator` が指定範囲 `[low, high]` 外の値を返さないこと（200 回以上の境界テスト PASS）
- [x] 有限 SRFI 158 ジェネレータの `eof-object?` 枯渇および `runs <= 0`・不正引数が Fail-Closed にエラー化されること
- [x] `tests/srfi/test_srfi_252_import.scm` が `./bin/proteus`, `./bin/proteus --no-jit`, `./bin/proteus --mode=eval`, `./bin/proteus-cng`, `./bin/proteus-vm`, および `./build/proteus-modular --target=elf` の全 6 経路で `PASS` すること
- [x] `make test_srfi_64`, `make test_srfi_252`, `make test_mix_equation_property` が PASS し、[`mk/test_suites.mk`](../../../../mk/test_suites.mk) の `TEST_PARALLEL_TARGETS` に `test_srfi_252` と `test_mix_equation_property` が編入されていること
- [x] [`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md) および [`docs/guide_testing.md`](../../../guide_testing.md) が実装実態と整合していること（相対パスのみ、絶対パスおよび file URI なし）
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `make -j4 jit cng vm`, `make check_scheme_no_diff`, `make test_fast`, `./bootstrap.sh`（`stage2 == stage3`）がすべて PASS すること
