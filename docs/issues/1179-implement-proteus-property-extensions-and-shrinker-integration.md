---
ID: 1179
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] (proteus property) 実戦 PBT 拡張ライブラリ新設・構造対応自動 Shrinking 統合・PEG ファザー連携 (ID: 1179)

## 1. 概要 / Summary

Phase P2a として、厳格な標準準拠層 `(srfi 252)`（[Issue #1178](1178-complete-srfi-252-full-compliance-and-srfi194-integration.md)）から明確に分離された **実戦プロパティベーステスト拡張層 `(proteus property)`** を新設し、Proteus 既存の縮小器・PEG ファザー資産を統合する。

- **`(proteus property)` ライブラリ新設**:
  - `(srfi 252)` を re-export しつつ、Proteus 独自の実戦 API を提供:
    - 再現性/CI 制御: `with-property-seed`, `property-random-seed-set!`, `property-random-seed-get`, 反復単位（per-iteration）シード記録、環境変数 `PROTEUS_PBT_SEED` / `PROTEUS_PBT_RUNS` / `PROTEUS_PBT_DEEP` 制御
    - 実戦ジェネレータ・コンビネータ: `exact-integer-range-generator`, `fixnum-boundary-generator`, `bignum-generator`, `ieee754-flonum-generator`, `unicode-char-generator`, `sexpr-generator`, `choose-from`, `one-of`, `weighted-generator`
- **構造対応自動 Shrinking のライブラリ昇格と統合**:
  - 既存 [`tests/compiler/shrinker.scm`](../../tests/compiler/shrinker.scm)（`shrink-scalar-int`, `shrink-ddmin-list`, `shrink-sexpr`, `shrink-failing-case`）を汎用ライブラリ `lib/core/shrink.scm` / `(proteus property shrinker)` へ昇格。
  - `current-property-shrinker` パラメータおよび `test-property/shrink` を提供し、失敗時のみ事後縮小（Post-hoc Structural Shrinking）を実行することで正常系 CI オーバーヘッドを 0% に保つ。
- **PEG 文法反転ファザーの PRNG 統一とジェネレータ化**:
  - [`src/peg/fuzzer.scm`](../../src/peg/fuzzer.scm) の重複 31-bit Xorshift32 を SRFI 27 `<random-source>` ベースへ統一し、SRFI 158 ジェネレータ出力（`peg-grammar->generator`）を提供する。
- **既存 Workbench PBT の移行**:
  - [`tests/workbench/test_mix_equation_property.scm`](../../tests/workbench/test_mix_equation_property.scm) の非公開 `%property-random-range` 直呼び（6 箇所）を `(proteus property)` 公開 API へ置換し、失敗時の生成後シード印字ずれ（42 行目）を修正する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [テストおよび検証ガイド](../guide_testing.md)
  - [Issue #1175: SRFI 194 乱数データジェネレータの実装](1175-implement-srfi-194-random-data-generators.md)
  - [Issue #1178: SRFI 252 公式全 31 エクスポート完全準拠化](1178-complete-srfi-252-full-compliance-and-srfi194-integration.md)
  - [Issue #1180: 数値タワー・Reader/Printer・Nanopass/LIR・Synapse 横断 PBT 展開](1180-expand-pbt-suites-across-numeric-tower-reader-compiler-and-synapse.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] `lib/proteus/property.sld`（新規）
- [ ] `lib/proteus/property/shrinker.sld`（新規）
- [ ] `lib/core/shrink.scm`（新規）
- [ ] [`tests/compiler/shrinker.scm`](../../tests/compiler/shrinker.scm)
- [ ] [`src/peg/fuzzer.scm`](../../src/peg/fuzzer.scm)
- [ ] [`tests/workbench/test_mix_equation_property.scm`](../../tests/workbench/test_mix_equation_property.scm)
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`mk/test_compiler.mk`](../../mk/test_compiler.mk)
- [ ] [`docs/guide_testing.md`](../guide_testing.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1179-implement-proteus-property-extensions-and-shrinker-integration`

1. （`/polish-issue` フェーズで `(proteus property)` エクスポート一覧・Shrinking フック契約・`src/peg/fuzzer.scm` アダプタ設計を策定）
2. `tests/compiler/shrinker.scm` を `lib/core/shrink.scm` へ昇格・一般化し、`lib/proteus/property/shrinker.sld` および `lib/proteus/property.sld` を新設する。
3. `src/peg/fuzzer.scm` の PRNG を SRFI 27 へ統一し、`peg-grammar->generator` を提供する。
4. `tests/workbench/test_mix_equation_property.scm` を `(proteus property)` へ移行し、生成前シードでの 1 発再現を保証する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `(import (proteus property))` および `(import (proteus property shrinker))` が全実行モード + AOT ELF で動作すること
- [ ] `test-property/shrink` が失敗時に最小化反例と元の反例・縮小ステップ数・再現シードを報告し、成功時の追加実行コストが 0 であること
- [ ] `src/peg/fuzzer.scm` の独自 Xorshift32 重複が廃止され SRFI 27 `<random-source>` ベースへ統一されていること
- [ ] `tests/workbench/test_mix_equation_property.scm` から非公開 `%property-random-range` 依存が撤廃され、出力シードで同一反例が 1 発再現できること
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `./bootstrap.sh`（`stage2 == stage3`）および関連テストが PASS すること
