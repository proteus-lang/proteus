---
ID: 1178
種別: Feature
優先度: High
ステータス: Open (In Progress)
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
  - 独自グローバル `box` の 31-bit Xorshift32 を廃止し、[Issue #1175](closed/1000-1499/1175-implement-srfi-194-random-data-generators.md) の SRFI 194（`current-random-source` タスクローカルパラメータ）および SRFI 27（[`lib/core/random.scm`](../../lib/core/random.scm) の 128-bit Xorshift128・無バイアス多倍長整数・53-bit 実数）へ統合する。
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
  - [Issue #1175: SRFI 194 乱数データジェネレータの実装](closed/1000-1499/1175-implement-srfi-194-random-data-generators.md)（完了済・前提依存）
  - [Issue #1177: SRFI 252 致命的バグ修正・SRFI 64 ランナー整合・(import (srfi 252)) ロード破綻修復](closed/1000-1499/1177-fix-srfi-252-critical-bugs-srfi64-integration-and-import.md)（完了済・前提依存）
  - [Issue #1179: (proteus property) 実戦 PBT 拡張・Shrinker 統合](1179-implement-proteus-property-extensions-and-shrinker-integration.md)（連携）
  - [Issue #821: SRFI 252 初期実装](closed/0500-0999/821-implement-srfi-252-property-based-testing-library.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 前提依存ファイル（Issue #1175 で新規作成）
- [ ] `lib/core/random_gen.scm`（前提: Issue #1175）
- [ ] `lib/srfi/194.sld`（前提: Issue #1175）

### 既存更新ファイル
- [ ] [`lib/srfi/252.sld`](../../lib/srfi/252.sld)
- [ ] [`lib/core/property.scm`](../../lib/core/property.scm)
- [ ] [`lib/core/generator.scm`](../../lib/core/generator.scm)
- [ ] [`lib/core/random.scm`](../../lib/core/random.scm)
- [ ] [`lib/core/posix.scm`](../../lib/core/posix.scm)
- [ ] [`src/core/helpers.scm`](../../src/core/helpers.scm)
- [ ] [`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm)
- [ ] [`src/driver/entries/stdlib_entry.scm`](../../src/driver/entries/stdlib_entry.scm)
- [ ] [`src/driver/entries/stdlib_gc_entry.scm`](../../src/driver/entries/stdlib_gc_entry.scm)
- [ ] [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm)
- [ ] [`mk/sources.mk`](../../mk/sources.mk)
- [ ] [`mk/build.mk`](../../mk/build.mk)
- [ ] [`mk/test_compiler.mk`](../../mk/test_compiler.mk)
- [ ] [`mk/test_runtime.mk`](../../mk/test_runtime.mk)
- [ ] [`tests/srfi/test_srfi_252.scm`](../../tests/srfi/test_srfi_252.scm)
- [ ] [`tests/srfi/test_srfi_252_import.scm`](../../tests/srfi/test_srfi_252_import.scm)
- [ ] [`tests/workbench/test_mix_equation_property.scm`](../../tests/workbench/test_mix_equation_property.scm)
- [ ] [`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md)
- [ ] [`docs/guide_testing.md`](../guide_testing.md)

---

## 4. セキュリティ・堅牢性要件 / Security & Robustness Considerations

1. **有界アロケーションとクランプ撤廃のバランス（CWE-400）**:
   - `max-length` の暗黙の 32 ハードクランプを撤廃しつつ、省略時デフォルト長（例: `list-generator-of` / `vector-generator-of` は `100`、文字列・バイトベクタも妥当な上限デフォルト）を設け、`max-length` が非負の正確整数であることを Fail-Closed 検証する。
2. **タスクローカル決定論的再現性（CWE-330）**:
   - グローバル可変 `box` `*property-random-seed*` を撤廃し、SRFI 194 `current-random-source`（`make-parameter`）へ統合する。SRFI 18 グリーンスレッド / Synapse 並行実行時の乱数競合を防ぎ、`parameterize` / `with-random-source` で 100% 再現可能とする。
3. **ランナーカプセル化と出力分離（CWE-754）**:
   - コアエンジン `%test-property-core` から `stdout` 直接出力（`%test-property-report-fail`）を撤廃し、全診断情報を SRFI 64 `test-result-set!` 経由で `property-test-runner` の `on-test-end` コールバックへ委譲する。これにより `test-runner-null` 使用時に完全サイレントとなることを保証する。

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1178-complete-srfi-252-full-compliance-and-srfi194-integration`

### Step 1: `lib/core/property.scm` 全面刷新（公式全 31 エクスポート & SRFI 194 / 158 統合）
- グローバル `box` 31-bit Xorshift32 を撤廃し、SRFI 194（`current-random-source`, `make-random-integer-generator`, `make-random-real-generator`, `make-random-boolean-generator`, `gsampling`）および SRFI 158（`gappend`, `list->generator`）で全ジェネレータを構成する。
- **テスト実行フォーム（5）**: `test-property`, `test-property-expect-fail`, `test-property-skip`, `test-property-error`, `test-property-error-type`（Issue #1177 の Fail-Closed / SRFI 64 公開 API 連携・`armed` パターンを維持しつつ、`stdout` 直書きを除去して `test-result-set!` に `'counterexample`, `'property-iteration`, `'property-runs`, `'property-error` を記録）。
- **テストランナー（1）**: `property-test-runner` — SRFI 64 互換ランナーの `test-runner-on-test-end!` で上記プロパティ診断フィールドを整形表示する専用ランナーを実装。
- **基本型ジェネレータ（5）**（0 引数・決定論的先頭エッジケース列）:
  - `boolean-generator`: `'(#t #f)` + 一様真偽値
  - `bytevector-generator`: `'(#u8())` + ランダム長・`0..255` バイト
  - `char-generator`: `'(#\null)` + 有効 Unicode スカラー値（サロゲート `0xD800..0xDFFF` 除外）
  - `string-generator`: `'("")` + `char-generator` ベース文字列
  - `symbol-generator`: `(list (string->symbol ""))` + ランダムシンボル
- **正確数ジェネレータ（6）**:
  - `exact-integer-generator`: `'(0 1 -1)` + 62-bit Fixnum/Bignum 境界値 + SRFI 194 一様整数
  - `exact-rational-generator`: `'(0 1 -1 1/2 -1/2)` + 非ゼロ分母分数
  - `exact-real-generator`: 正確整数・有理数の混合
  - `exact-integer-complex-generator`: `'(0 1 -1 0+1i 0-1i 1+1i -1-1i)` + 正確整数実部/虚部
  - `exact-complex-generator`: `'(0 1 -1 0+1i 0-1i 1/2+1/2i -1/2-1/2i)` + 正確有理数実部/虚部
  - `exact-number-generator`: `gsampling` による `exact-real-generator` / `exact-complex-generator` 混合
- **非正確数ジェネレータ（5）**:
  - `inexact-integer-generator`: `'(0.0 -0.0 1.0 -1.0)` + `inexact` 整数
  - `inexact-rational-generator`: `'(0.0 -0.0 1.0 -1.0 0.5 -0.5)` + 有限非正確実数（`rational?` を常に満たすよう `+inf.0`/`-inf.0`/`+nan.0` を厳格除外）
  - `inexact-real-generator`: `'(0.0 -0.0 1.0 -1.0 +inf.0 -inf.0 +nan.0)` + 非正規化数/大数/SRFI 194 一様実数
  - `inexact-complex-generator`: `'(0.0+0.0i 1.0+0.0i 0.0+1.0i +inf.0+inf.0i +nan.0+nan.0i)` + 非正確実部/虚部
  - `inexact-number-generator`: `gsampling` による `inexact-real-generator` / `inexact-complex-generator` 混合
- **一般数ジェネレータ（5）**: `integer-generator`, `rational-generator`, `real-generator`, `complex-generator`, `number-generator` — 各正確/非正確ペアを `gsampling` で混合。
- **特殊/複合ジェネレータ（4）**:
  - `list-generator-of` `(subgen [max-length])`: 先頭に `'()`、以降長さ `[1, max-length]`（32 ハードクランプ撤廃・EOF 伝播）
  - `vector-generator-of` `(subgen [max-length])`: 先頭に `#()`、以降長さ `[1, max-length]`（32 ハードクランプ撤廃・EOF 伝播）
  - `pair-generator-of` `(subgen-car [subgen-cdr])`: 1 引数時は双方に `subgen-car` を使用（EOF 伝播）
  - `procedure-generator-of` `(subgen)`: 任意引数 `(lambda args (subgen))` を返す
- 非標準 6 シンボル（`pair-generator`, `list-generator`, `vector-generator`, `sexpr-generator`, `property-random-seed-set!`, `property-random-seed-get`）を `(srfi 252)` から除去（[Issue #1179](1179-implement-proteus-property-extensions-and-shrinker-integration.md) で `(proteus property)` へ分離）。

### Step 2: `lib/srfi/252.sld` 公式 31 エクスポート厳格化
- [`lib/srfi/252.sld`](../../lib/srfi/252.sld) を公式 SRFI 252 の全 **31 シンボルのみ** の `export` へ厳格化する。
- `import` を `(scheme base)`, `(scheme case-lambda)`, `(scheme complex)`, `(scheme write)`, `(srfi 64)`, `(srfi 158)`, `(srfi 194)` へ更新する。

### Step 3: ビルド階層整理・`PROTEUS_LARGE_LIBS` 移設・AOT / インタプリタ整合
1. [`mk/sources.mk`](../../mk/sources.mk)、[`src/driver/entries/stdlib_entry.scm`](../../src/driver/entries/stdlib_entry.scm)、[`src/driver/entries/stdlib_gc_entry.scm`](../../src/driver/entries/stdlib_gc_entry.scm) から `lib/core/property.scm` を外し、[`mk/sources.mk`](../../mk/sources.mk) の `PROTEUS_LARGE_LIBS` へ移設する。
2. [`src/frontends/scheme/010_library.scm`](../../src/frontends/scheme/010_library.scm)（34–35 行目）: `aot-stdlib-baked-library-name?` から `252` を削除し（`64` は維持）、AOT `--target=elf` が `lib/srfi/252.sld` と推移的依存（`194`, `158`, `27`）をオンデマンド展開できるようにする。
3. [`mk/build.mk`](../../mk/build.mk)（457, 496 行目）: `build/proteus_jit_combined.scm` および `build/proteus_vm_combined.scm` で `lib/core/generator.scm` を `lib/core/random_gen.scm` の前に配置し、`lib/core/property.scm` を `lib/core/random_gen.scm` の後ろへ移動する。
4. [`src/driver/interpreter_large_libs.scm`](../../src/driver/interpreter_large_libs.scm) の `%build-srfi-252-bindings` を公式 31 シンボルのみへ更新する。

### Step 4: テスト刷新・既存 PBT 移行・AU 再監査・ドキュメント更新
1. [`mk/test_compiler.mk`](../../mk/test_compiler.mk)（729–733 行目）の `test_mix_equation_property` に `lib/core/random.scm lib/core/generator.scm lib/core/random_gen.scm` を追加し、[`tests/workbench/test_mix_equation_property.scm`](../../tests/workbench/test_mix_equation_property.scm) の非公開 `%property-random-range` / `property-random-seed-*` 依存を SRFI 194 公開 API（`current-random-source`, `random-source-pseudo-randomize!`, `make-random-integer-generator`）へ移行する。
2. [`tests/srfi/test_srfi_252.scm`](../../tests/srfi/test_srfi_252.scm)、[`tests/srfi/test_srfi_252_import.scm`](../../tests/srfi/test_srfi_252_import.scm)、[`mk/test_runtime.mk`](../../mk/test_runtime.mk)（`test_srfi_252`）を更新し、全 31 エクスポート・先頭エッジケース列・`property-test-runner` 整形出力・`test-runner-null` 完全サイレント・5 インタプリタモード + AOT ELF インポートを検証する。
3. AU（Systems Auditor）による再監査で「適正」を取得し、[`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) の SRFI 252 評価を `△` → `◎` へ更新、[`docs/guide_testing.md`](../guide_testing.md) を同期する。

---

## 6. 完了条件 / Success Criteria (DoD)

- [ ] [`lib/srfi/252.sld`](../../lib/srfi/252.sld) が SRFI 252 公式仕様の全 31 シンボルのみを過不足なくエクスポートすること（欠落 0・非標準混入 0）
- [ ] 全ジェネレータが SRFI 194 `current-random-source`（SRFI 27 基盤）と連携し、`parameterize` / `with-random-source` による決定論的・タスクローカル安全な再現性を持つこと
- [ ] 各基本型ジェネレータが仕様準拠の先頭エッジケース列を決定論的に出力し、`max-len` 32 ハードクランプが撤廃されていること
- [ ] `property-test-runner` が反例・試行回数・エラー情報を整形出力し、コアエンジンに `stdout` 直書きが残らないこと（`test-runner-null` 使用時に完全サイレント）
- [ ] `lib/core/property.scm` が `PROTEUS_LARGE_LIBS` へ移設され、`aot-stdlib-baked-library-name?` から `252` が除外されていること（`64` は維持）
- [ ] 全 31 シンボル・正例/負例・`test-property-expect-fail` 全入力失敗意味論を含む `make test_srfi_252` が 5 インタプリタモード + AOT ELF で 100% PASS し、`make test_mix_equation_property`, `make test_srfi_64`, `make test_srfi_194` も PASS すること
- [ ] AU 再監査で「適正」判定を取得し、[`docs/ref_r7rs_compliance.md`](../ref_r7rs_compliance.md) が `◎` に更新され、`(features)` / `cond-expand` の `srfi-252` 公開根拠が確立されること
- [ ] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `bash .githooks/pre-commit`, `./bootstrap.sh`（`stage2 == stage3`）, `make -j4 jit cng vm`, `make check_scheme_no_diff`, `make test_fast`, `make test_verify_regression` がすべて PASS すること
