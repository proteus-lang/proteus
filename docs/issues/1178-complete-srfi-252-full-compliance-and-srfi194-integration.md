---
ID: 1178
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] SRFI 252 公式全 31 エクスポート完全準拠化・SRFI 194 連携・決定論エッジケース生成器・property-test-runner 実装 (ID: 1178)

## 1. 概要 / Summary

Phase P1 として、[`lib/srfi/252.sld`](../../lib/srfi/252.sld) および [`lib/core/property.scm`](../../lib/core/property.scm) を **SRFI 252 公式仕様（全 31 エクスポート・SRFI 64 / 158 / 194 準拠）へ 100% 完全準拠化** し、AU 再監査で「適正」および `◎` / `(features)` `srfi-252` 公開根拠を確立する。

- **欠落 10 シンボルの完全実装**:
  - 正確数（1）: `exact-integer-complex-generator`（`exact-complex-generator` は有理数部も生成するよう是正）
  - 一般数（5）: `complex-generator`, `integer-generator`, `number-generator`, `rational-generator`, `real-generator`
  - 特殊/複合（4）: `list-generator-of`, `pair-generator-of`（1 引数 / 2 引数対応）, `procedure-generator-of`, `vector-generator-of`
- **名前空間の厳格化**:
  - 公式仕様外の 6 シンボル（旧名 `pair-generator`, `list-generator`, `vector-generator`、独自 `sexpr-generator`, `property-random-seed-set!`, `property-random-seed-get`）を `(srfi 252)` から分離し、[Issue #1179](1179-implement-proteus-property-extensions-and-shrinker-integration.md) の `(proteus property)` へ移行する。
- **PRNG / 乱数基盤の SRFI 194・SRFI 27 統合**:
  - 独自グローバル `box` の 31-bit Xorshift32 を廃止し、[Issue #1175](1175-implement-srfi-194-random-data-generators.md) の SRFI 194（`current-random-source` タスクローカルパラメータ）および SRFI 27（[`lib/core/random.scm`](../../lib/core/random.scm) の 128-bit Xorshift128・無バイアス多倍長整数・53-bit 実数）へ統合する。
- **決定論的先頭エッジケース列の実装**:
  - SRFI 158（[`lib/core/generator.scm`](../../lib/core/generator.scm)）の `gappend` を用い、全組み込みジェネレータの先頭で仕様通りのエッジケース列（62-bit Fixnum 境界, Bignum, IEEE 754 `0.0`/`-0.0`/`+inf.0`/`-inf.0`/`+nan.0`/非正規化数, `#\null`/Unicode, `""`/`||`/`#u8()`/`'()`/`#()`）を決定論的に生成し、以降一様分布へ遷移させる。また `max-len` の 32 ハードクランプを撤廃する。
- **`property-test-runner` の実質実装と出力分離**:
  - 単なる `(test-runner-simple)` エイリアスを廃止し、SRFI 64 `on-test-end` コールバックで結果 alist の反例・試行回数・エラー情報を整形出力する専用ランナーを実装する。コアエンジンからの `stdout` 直接出力を撤廃する。
- **ビルド階層整理**:
  - [`lib/core/property.scm`](../../lib/core/property.scm) を `PROTEUS_STD_LIBS`（`stdlib_entry.scm` / `stdlib_gc_entry.scm`）から `PROTEUS_LARGE_LIBS` へ移設しつつ、5 インタプリタモード + AOT ELF ポータビリティを維持する。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [SRFI 252 公式仕様](https://srfi.schemers.org/srfi-252/srfi-252.html)
  - [R7RS 仕様準拠状況リファレンス](../ref_r7rs_compliance.md)
  - [Issue #1175: SRFI 194 乱数データジェネレータの実装](1175-implement-srfi-194-random-data-generators.md)（前提依存）
  - [Issue #1177: SRFI 252 致命的バグ修正・SRFI 64 ランナー整合・(import (srfi 252)) ロード破綻修復](closed/1000-1499/1177-fix-srfi-252-critical-bugs-srfi64-integration-and-import.md)（完了済・前提依存）
  - [Issue #1179: (proteus property) 実戦 PBT 拡張・Shrinker 統合](1179-implement-proteus-property-extensions-and-shrinker-integration.md)（連携）
  - [Issue #821: SRFI 252 初期実装](closed/0500-0999/821-implement-srfi-252-property-based-testing-library.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [`lib/srfi/252.sld`](../../lib/srfi/252.sld)
- [ ] [`lib/core/property.scm`](../../lib/core/property.scm)
- [ ] [`lib/core/generator.scm`](../../lib/core/generator.scm)
- [ ] [`lib/core/random.scm`](../../lib/core/random.scm)
- [ ] [`lib/core/posix.scm`](../../lib/core/posix.scm)
- [ ] [`src/core/helpers.scm`](../../src/core/helpers.scm)
- [ ] [`src/driver/entries/stdlib_entry.scm`](../../src/driver/entries/stdlib_entry.scm)
- [ ] [`src/driver/entries/stdlib_gc_entry.scm`](../../src/driver/entries/stdlib_gc_entry.scm)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`mk/build.mk`](../../mk/build.mk)
- [ ] [`mk/test_runtime.mk`](../../mk/test_runtime.mk)
- [ ] [`tests/srfi/test_srfi_252.scm`](../../tests/srfi/test_srfi_252.scm)
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)
- [ ] [`docs/guide_testing.md`](../guide_testing.md)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1178-complete-srfi-252-full-compliance-and-srfi194-integration`

1. （`/polish-issue` フェーズで全 31 エクスポートの厳密シグネチャ・各型先頭エッジケース列・SRFI 194 依存グラフ・既存テスト移行手順を策定）
2. 欠落 10 シンボル実装、既存ジェネレータの仕様適合修正（`exact-complex`, `inexact-rational`, `char`, `string`, `symbol`, `bytevector`, `max-len` 制限撤廃）、非標準 6 シンボルの `(srfi 252)` からの分離を行う。
3. PRNG を SRFI 194 / SRFI 27 ベースへ置換し、`property-test-runner` の専用 `on-test-end` 整形出力を実装する。
4. `property.scm` を `PROTEUS_LARGE_LIBS` へ移設し、全 31 エクスポートを検証するテストスイートを 5 インタプリタモード + AOT ELF で通す。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] [`lib/srfi/252.sld`](../../lib/srfi/252.sld) が SRFI 252 公式仕様の全 31 シンボルのみを過不足なくエクスポートすること
- [ ] 全ジェネレータが SRFI 194 `current-random-source`（SRFI 27 基盤）と連携し、`parameterize` による決定論的・タスクローカル安全な再現性を持つこと
- [ ] 各基本型ジェネレータが仕様準拠の先頭エッジケース列を決定論的に出力し、`max-len` 32 ハードクランプが撤廃されていること
- [ ] `property-test-runner` が反例・試行回数・エラー情報を整形出力し、コアエンジンに `stdout` 直書きが残らないこと
- [ ] 全 31 シンボル・正例/負例・`test-property-expect-fail` 全入力失敗意味論を含むテストスイートが 5 インタプリタモード + AOT ELF で 100% PASS すること
- [ ] AU 再監査で「適正」判定を取得し、[`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) の `◎` および `(features)` / `cond-expand` の `srfi-252` 公開根拠が確立されること
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
