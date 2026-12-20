---
ID: 1179
種別: Feature
優先度: Medium
ステータス: Open (In Progress)
---

# [FEAT/ENH] (proteus property) 実戦 PBT 拡張ライブラリ新設・構造対応自動 Shrinking 統合・PEG ファザー連携 (ID: 1179)

## 1. 概要 / Summary

Phase P2a として、厳格な標準準拠層 `(srfi 252)`（[Issue #1178](closed/1000-1499/1178-complete-srfi-252-full-compliance-and-srfi194-integration.md)）から明確に分離された **実戦プロパティベーステスト拡張層 `(proteus property)`** を新設し、Proteus 既存の縮小器・PEG ファザー資産を統合する。

- **`(proteus property)` ライブラリ新設**:
  - `(srfi 252)` 公式全 31 シンボルを re-export しつつ、Proteus 独自の実戦 API を提供:
    - 再現性/CI 制御: `with-property-seed`, `property-random-seed-set!`, `property-random-seed-get`, `pbt-env-runs`, `pbt-env-seed`, `pbt-deep-mode?`
    - 実戦ジェネレータ・コンビネータ: `exact-integer-range-generator`, `fixnum-boundary-generator`, `bignum-generator`, `ieee754-flonum-generator`, `unicode-char-generator`, `sexpr-generator`, `choose-from`, `one-of`, `weighted-generator`, `peg-grammar->generator`
    - Shrinking 統合: `current-property-shrinker`, `test-property/shrink`
- **構造対応自動 Shrinking のライブラリ昇格と統合**:
  - 既存 [`tests/compiler/shrinker.scm`](../../tests/compiler/shrinker.scm)（`shrink-sexpr-size`, `shrink-scalar-int`, `shrink-ddmin-list`, `shrink-sexpr`, `shrink-failing-case`）を汎用ライブラリ `lib/core/shrink.scm` / `(proteus property shrinker)` へ昇格し、ベクタ・文字列・バイトベクタ・多引数タプル（`args` リスト）縮小へ一般化。
  - `current-property-shrinker` パラメータおよび `test-property/shrink` により、失敗時のみ事後縮小（Post-hoc Structural Shrinking）を実行することで正常系 CI オーバーヘッドを 0% に保つ。
- **PEG 文法反転ファザーの PRNG 統一とジェネレータ化**:
  - [`src/peg/fuzzer.scm`](../../src/peg/fuzzer.scm) の重複 31-bit Xorshift32（`make-peg-rng` / `peg-rng-next!`）を SRFI 27 `<random-source>` ベースへ統一し、SRFI 158 ジェネレータ出力（`peg-grammar->generator`）を提供する。
- **既存 Workbench PBT の移行**:
  - [`tests/workbench/test_mix_equation_property.scm`](../../tests/workbench/test_mix_equation_property.scm) の非公開 `%property-random-range` 直呼び（6 箇所）を `(proteus property)` 公開 API へ置換し、失敗時の生成後シード印字ずれ（42 行目）を修正する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [テストおよび検証ガイド](../guide_testing.md)
  - [Issue #1175: SRFI 194 乱数データジェネレータの実装](closed/1000-1499/1175-implement-srfi-194-random-data-generators.md)（完了済）
  - [Issue #1177: SRFI 252 致命的バグ修正・SRFI 64 ランナー整合・(import (srfi 252)) ロード破綻修復](closed/1000-1499/1177-fix-srfi-252-critical-bugs-srfi64-integration-and-import.md)（完了済）
  - [Issue #1178: SRFI 252 公式全 31 エクスポート完全準拠化](closed/1000-1499/1178-complete-srfi-252-full-compliance-and-srfi194-integration.md)（完了済・前提依存）
  - [Issue #1180: 数値タワー・Reader/Printer・Nanopass/LIR・Synapse 横断 PBT 展開](1180-expand-pbt-suites-across-numeric-tower-reader-compiler-and-synapse.md)（後続）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規作成ファイル
- [ ] `lib/core/shrink.scm`（新規: 汎用構造対応シュリンカーコア）
- [ ] `lib/core/property_ext.scm`（新規: `(proteus property)` 実戦拡張コア）
- [ ] `lib/proteus/property.sld`（新規: R7RS `(proteus property)` ライブラリ定義）
- [ ] `lib/proteus/property/shrinker.sld`（新規: R7RS `(proteus property shrinker)` ライブラリ定義）
- [ ] `tests/srfi/test_proteus_property.scm`（新規: 拡張 API・縮小器・環境変数検証テスト）
- [ ] `tests/srfi/test_proteus_property_import.scm`（新規: 5 インタプリタモード + AOT ELF インポートテスト）

### 既存更新ファイル
- [ ] [`tests/compiler/shrinker.scm`](../../tests/compiler/shrinker.scm)（`lib/core/shrink.scm` への昇格・互換維持）
- [ ] [`src/peg/fuzzer.scm`](../../src/peg/fuzzer.scm)（SRFI 27 `<random-source>` 統一・`peg-grammar->generator`）
- [ ] [`tests/workbench/test_mix_equation_property.scm`](../../tests/workbench/test_mix_equation_property.scm)（`(proteus property)` 移行・生成前シード記録）
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)（`(proteus property)` / `(proteus property shrinker)` 登録）
- [ ] [`mk/sources.mk`](../../mk/sources.mk)（`PROTEUS_LARGE_LIBS` への `lib/core/shrink.scm`, `lib/core/property_ext.scm` 追加）
- [ ] [`mk/build.mk`](../../mk/build.mk)（`build/proteus_jit_combined.scm` および `build/proteus_vm_combined.scm` 更新）
- [ ] [`mk/test_compiler.mk`](../../mk/test_compiler.mk)（`test_self_dast_smoke`, `fuzz_self_dast_deep`, `lint_sexpr` 更新）
- [ ] [`mk/test_runtime.mk`](../../mk/test_runtime.mk)（`test_proteus_property` ターゲット新設）
- [ ] [`mk/test_suites.mk`](../../mk/test_suites.mk)（`test_scheme_shard_3` 更新・`test_proteus_property` 編入）
- [ ] [`docs/guide_testing.md`](../guide_testing.md)（`(proteus property)` / `test-property/shrink` / `PROTEUS_PBT_*` 追記）

---

## 4. セキュリティ・堅牢性要件 / Security & Robustness Considerations

1. **有界縮小と停止保証（CWE-400 / CWE-835）**:
   - `lib/core/shrink.scm` は `max-steps` 予算（デフォルト 500）および **厳密な単調サイズ減少**（`(< (shrink-sexpr-size cand) best-size)`）を強制し、縮小処理が有限時間で必ず停止することを保証する。
   - `test-property/shrink` は失敗時のみ事後縮小を実行し、正常系 CI の追加オーバーヘッドを 0% に維持する。
2. **環境変数パースの Fail-Closed 検証（CWE-20）**:
   - `PROTEUS_PBT_SEED` / `PROTEUS_PBT_RUNS` / `PROTEUS_PBT_DEEP` は整数性・範囲・非空文字列を厳格検証し、不正値では明示エラーまたは安全なデフォルトへ Fail-Closed に処理する。
3. **反復単位の決定論的再現性（CWE-330）**:
   - 各試行の引数生成 **前** に SRFI 27 `random-source-state-ref`（またはシード・イテレーション番号）を記録し、失敗時に出力された状態・シードで同一反例を 1 発再現可能とする（[`tests/workbench/test_mix_equation_property.scm`](../../tests/workbench/test_mix_equation_property.scm) 42 行目の生成後シード印字ずれを根治）。

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1179-implement-proteus-property-extensions-and-shrinker-integration`

### Step 1: `lib/core/shrink.scm` & `lib/proteus/property/shrinker.sld`（縮小器昇格と一般化）
1. [`tests/compiler/shrinker.scm`](../../tests/compiler/shrinker.scm)（`shrink-sexpr-size`, `shrink-scalar-int`, `shrink-ddmin-list`, `shrink-sexpr`, `shrink-failing-case`）を `lib/core/shrink.scm` へ昇格し、`;; §1..§3` セクションコメントおよび `make lint_sexpr` 準拠を確保する。
2. ベクタ（`shrink-vector`）、文字列（`shrink-string`）、バイトベクタ（`shrink-bytevector`）、多引数タプル（`shrink-args-tuple`）への縮小器一般化を追加する。
3. [`mk/test_compiler.mk`](../../mk/test_compiler.mk)（`test_self_dast_smoke`, `fuzz_self_dast_deep`, `lint_sexpr`）および [`mk/test_suites.mk`](../../mk/test_suites.mk)（`test_scheme_shard_3`）を `lib/core/shrink.scm` ロードへ更新し、既存 `test_self_dast.scm` との 100% 互換を維持する。

### Step 2: `lib/core/property_ext.scm` & `lib/proteus/property.sld`（実戦 PBT 拡張層）
1. `(srfi 252)` 公式全 31 シンボルを re-export した上で、以下の拡張を提供する:
   - **シード / CI 制御**: `with-property-seed`, `property-random-seed-set!`, `property-random-seed-get`（内部は SRFI 194 `current-random-source` + SRFI 27 `random-source-pseudo-randomize!`）, `pbt-env-runs`, `pbt-env-seed`, `pbt-deep-mode?`
   - **実戦ジェネレータ / コンビネータ**: `exact-integer-range-generator`, `fixnum-boundary-generator`, `bignum-generator`, `ieee754-flonum-generator`, `unicode-char-generator`, `sexpr-generator`, `choose-from`, `one-of`, `weighted-generator`, `peg-grammar->generator`
   - **Shrinking 統合**: `current-property-shrinker`（`make-parameter #f`）、`test-property/shrink`（失敗時のみ `shrink-failing-case` で `args` を事後縮小し、SRFI 64 `test-result-set!` に `'counterexample`［最小化後］, `'original-counterexample`, `'shrink-steps`, `'random-state` を記録）
2. [`mk/sources.mk`](../../mk/sources.mk)（`PROTEUS_LARGE_LIBS`）、[`mk/build.mk`](../../mk/build.mk)、および [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm) に `(proteus property)` および `(proteus property shrinker)` を登録する。

### Step 3: `src/peg/fuzzer.scm` の SRFI 27 統一とジェネレータ化
1. [`src/peg/fuzzer.scm`](../../src/peg/fuzzer.scm)（16–55 行目）の重複 31-bit Xorshift32（`make-peg-rng` / `peg-rng-next!`）を SRFI 27 `<random-source>` ベースへ統一する（`test_self_dast_smoke` / `fuzz_self_dast_deep` / `test_scheme_shard_3` のプリロードへ `lib/core/random.scm` を追加）。
2. `peg-fuzz-generate` をラップした SRFI 158 ジェネレータ `peg-grammar->generator` を提供する。

### Step 4: `test_mix_equation_property.scm` 移行・テスト新設・ガイド更新
1. [`tests/workbench/test_mix_equation_property.scm`](../../tests/workbench/test_mix_equation_property.scm) を `(proteus property)`（`exact-integer-range-generator`, `choose-from`, `with-property-seed`）へ移行し、生成前シード/状態記録による 1 発再現を保証する。
2. `tests/srfi/test_proteus_property.scm` および `tests/srfi/test_proteus_property_import.scm`（5 インタプリタモード + AOT ELF）を作成し、[`mk/test_runtime.mk`](../../mk/test_runtime.mk), [`mk/test_compiler.mk`](../../mk/test_compiler.mk), [`mk/test_suites.mk`](../../mk/test_suites.mk) へ登録する。
3. [`docs/guide_testing.md`](../guide_testing.md) に `(proteus property)`, `test-property/shrink`, および `PROTEUS_PBT_*` 環境変数の利用手順を追記する。

---

## 6. 完了条件 / Success Criteria (DoD)

- [ ] `(import (proteus property))` および `(import (proteus property shrinker))` が全 5 インタプリタモード + AOT ELF（`--target=elf`）で動作すること
- [ ] `test-property/shrink` が失敗時に最小化反例・元の反例・縮小ステップ数・再現状態/シードを報告し、成功時の追加実行コストが 0 であること
- [ ] `src/peg/fuzzer.scm` の独自 Xorshift32 重複が廃止され SRFI 27 `<random-source>` ベースへ統一され、`test_self_dast_smoke` および `test_scheme_shard_3` が 100% PASS すること
- [ ] [`tests/workbench/test_mix_equation_property.scm`](../../tests/workbench/test_mix_equation_property.scm) から非公開 `%property-random-range` 依存が撤廃され、出力シード/状態で同一反例が 1 発再現できること
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `bash .githooks/pre-commit`, `./bootstrap.sh`（`stage2 == stage3`）, `make -j4 jit cng vm`, `make check_scheme_no_diff`, `make test_fast`, `make test_verify_regression` および関連テストがすべて PASS すること
