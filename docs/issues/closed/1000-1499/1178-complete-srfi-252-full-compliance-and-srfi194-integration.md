---
ID: 1178
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-20
---

# [FEAT/ENH] SRFI 252 公式全 31 エクスポート完全準拠化・SRFI 194 連携・決定論エッジケース生成器・property-test-runner 実装 (ID: 1178)

## 1. 概要 / Summary

Phase P1 として、[`lib/srfi/252.sld`](../../../../lib/srfi/252.sld) および [`lib/core/property.scm`](../../../../lib/core/property.scm) を **SRFI 252 公式仕様（全 31 エクスポート・SRFI 64 / 194 準拠）へ完全準拠化** し、AU 再監査 **`限定付適正`**（Critical: 0 / Major: 0、動的証跡添付済）および [`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md) の `◎` 評価根拠を確立した。

- **欠落 10 シンボルの完全実装**:
  - 正確数（1）: `exact-integer-complex-generator`（`exact-complex-generator` は有理数部も生成するよう是正）
  - 一般数（5）: `complex-generator`, `integer-generator`, `number-generator`, `rational-generator`, `real-generator`
  - 特殊/複合（4）: `list-generator-of`, `pair-generator-of`（1 引数 / 2 引数対応）, `procedure-generator-of`, `vector-generator-of`
- **名前空間の厳格化**:
  - 公式仕様外の 6 シンボル（旧名 `pair-generator`, `list-generator`, `vector-generator`、独自 `sexpr-generator`, `property-random-seed-set!`, `property-random-seed-get`）を `(srfi 252)` および `lib/core/property.scm` から完全除去（[Issue #1179](../../1179-implement-proteus-property-extensions-and-shrinker-integration.md) で `(proteus property)` へ分離予定）。
- **PRNG / 乱数基盤の SRFI 194・SRFI 27 統合**:
  - 独自グローバル `box` の 31-bit Xorshift32 を撤廃し、[Issue #1175](1175-implement-srfi-194-random-data-generators.md) の SRFI 194（`current-random-source` タスクローカルパラメータ）および SRFI 27（[`lib/core/random.scm`](../../../../lib/core/random.scm) の 128-bit Xorshift128・無バイアス多倍長整数・53-bit 実数）へ統合。
- **決定論的先頭エッジケース列の実装**:
  - 全組み込みジェネレータの先頭で仕様・Proteus ランタイム準拠のエッジケース列（59-bit signed fixnum 境界 `[-2^58, 2^58-1]`・Bignum, IEEE 754 `0.0`/`-0.0`/`+inf.0`/`-inf.0`/`+nan.0`, `#\null`/Unicode 非サロゲート, `""`/`||`/`#u8()`/`'()`/`#()`）を決定論的に生成し、以降一様分布へ遷移。`max-len` の 32 ハードクランプも撤廃。
- **`property-test-runner` の実質実装と出力分離**:
  - 単なる `(test-runner-simple)` エイリアスを廃止し、SRFI 64 `on-test-end` コールバックで `test-result-alist` の反例・試行回数・結果・エラー・`'random-source-state` を整形出力する専用ランナーを実装。コアエンジンからの `stdout` 直接出力を撤廃（`test-runner-null` 使用時に完全サイレント）。
- **ビルド階層整理**:
  - [`lib/core/property.scm`](../../../../lib/core/property.scm) を `PROTEUS_STD_LIBS`（`stdlib_entry.scm` / `stdlib_gc_entry.scm`）から `PROTEUS_LARGE_LIBS` へ移設し、[`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm) の `aot-stdlib-baked-library-name?` から `252` を除外（`64` は維持）して全 5 インタプリタモード + AOT ELF（`--target=elf`）ポータビリティを検証。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [SRFI 252 公式仕様](https://srfi.schemers.org/srfi-252/srfi-252.html)
  - [R7RS 仕様準拠状況リファレンス](../../../ref_r7rs_compliance.md)
  - [Issue #1175: SRFI 194 乱数データジェネレータの実装](1175-implement-srfi-194-random-data-generators.md)（完了済・前提依存）
  - [Issue #1177: SRFI 252 致命的バグ修正・SRFI 64 ランナー整合・(import (srfi 252)) ロード破綻修復](1177-fix-srfi-252-critical-bugs-srfi64-integration-and-import.md)（完了済・前提依存）
  - [Issue #1179: (proteus property) 実戦 PBT 拡張・Shrinker 統合](../../1179-implement-proteus-property-extensions-and-shrinker-integration.md)（連携）
  - [Issue #821: SRFI 252 初期実装](../0500-0999/821-implement-srfi-252-property-based-testing-library.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 前提依存ファイル（Issue #1175 で新規作成・完了済）
- [x] [`lib/core/random_gen.scm`](../../../../lib/core/random_gen.scm)（前提: Issue #1175）
- [x] [`lib/srfi/194.sld`](../../../../lib/srfi/194.sld)（前提: Issue #1175）

### 既存更新ファイル
- [x] [`lib/srfi/252.sld`](../../../../lib/srfi/252.sld)（公式全 31 シンボルのみ export・`import` 整備）
- [x] [`lib/core/property.scm`](../../../../lib/core/property.scm)（全面刷新・SRFI 194 統合・先頭エッジ列・`property-test-runner`・`stdout` 分離）
- [x] [`lib/core/generator.scm`](../../../../lib/core/generator.scm)（参照のみ・インライン `%property-edge-then` 採用により無変更）
- [x] [`lib/core/random.scm`](../../../../lib/core/random.scm)（参照のみ・無変更）
- [x] [`lib/core/posix.scm`](../../../../lib/core/posix.scm)（`srfi-252` 既に `(features)` 公開済・無変更）
- [x] [`src/core/helpers.scm`](../../../../src/core/helpers.scm)（`srfi-252` 既に `proteus-supported-feature?` 登録済・無変更）
- [x] [`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm)（`aot-stdlib-baked-library-name?` から `252` 除外、`64` 維持）
- [x] [`src/driver/entries/stdlib_entry.scm`](../../../../src/driver/entries/stdlib_entry.scm)（`lib/core/property.scm` 削除）
- [x] [`src/driver/entries/stdlib_gc_entry.scm`](../../../../src/driver/entries/stdlib_gc_entry.scm)（`lib/core/property.scm` 削除）
- [x] [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm)（`%build-srfi-252-bindings` を公式 31 シンボルへ更新）
- [x] [`mk/sources.mk`](../../../../mk/sources.mk)（`PROTEUS_STD_LIBS` から `PROTEUS_LARGE_LIBS` へ移設）
- [x] [`mk/build.mk`](../../../../mk/build.mk)（`proteus_jit_combined.scm` / `proteus_vm_combined.scm` で `random_gen.scm` の直後へ移動）
- [x] [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)（`test_mix_equation_property` に `lib/core/random.scm lib/core/random_gen.scm` 追加）
- [x] [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk)（`test_srfi_252` に 31 エクスポート一致チェック追加・`random.scm random_gen.scm property.scm` 結合）
- [x] [`tests/srfi/test_srfi_252.scm`](../../../../tests/srfi/test_srfi_252.scm)（全 31 API・エッジ列・`max-len=200`・`'random-source-state` 再現・ランナー整形/サイレント・SRFI 64 厳密カウント・EOF 伝播・ローカル S 式ラウンドトリップ）
- [x] [`tests/srfi/test_srfi_252_import.scm`](../../../../tests/srfi/test_srfi_252_import.scm)（全 31 シンボル・SRFI 194 決定論・5 モード＋AOT ELF 検証）
- [x] [`tests/workbench/test_mix_equation_property.scm`](../../../../tests/workbench/test_mix_equation_property.scm)（`random-source-pseudo-randomize!` / `make-random-integer-generator` / `random-source-state-ref` へ移行）
- [x] [`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md)（SRFI 252 ステータスを `△` → `◎` へ更新）
- [x] [`docs/guide_testing.md`](../../../guide_testing.md)（公式 31 シンボル・SRFI 194 再現手順・`property-test-runner` 整形仕様・`(proteus property)` 分離注記へ更新）

---

## 4. セキュリティ・堅牢性要件 / Security & Robustness Considerations

1. **有界アロケーションとクランプ撤廃（CWE-400）**: `max-length` の 32 ハードクランプを撤廃し、省略時デフォルト長 `100` を維持しつつ非負正確整数を Fail-Closed 検証。
2. **タスクローカル決定論的再現性（CWE-330）**: グローバル可変 `box` `*property-random-seed*` を撤廃し、SRFI 194 `current-random-source`（`make-parameter`）と `'random-source-state`（`random-source-state-ref` / `random-source-state-set!`）へ統合。
3. **ランナーカプセル化と出力分離（CWE-754）**: コアエンジン `%test-property-core` から `stdout` 直接出力を完全撤廃し、全診断情報を SRFI 64 `test-result-set!` 経由で `property-test-runner` の `on-test-end` コールバックへ委譲（`test-runner-null` 使用時に完全サイレント）。

---

## 5. 実装詳細・承認済み逸脱事項 / Implementation Details & Documented Deviations

Branch: `feat/1178-complete-srfi-252-full-compliance-and-srfi194-integration`

当初計画からの技術的根拠に基づく逸脱事項・検証時修正（AU 監査にて全 6 項目「妥当（承認）」）:

1. **インライン `%property-edge-then`（SRFI 158 非依存）**: `proteus_jit_combined.scm` / `proteus_vm_combined.scm` に `lib/core/generator.scm` が含まれないため、`(gappend (list->generator edges) gen)` と等価な 9 行の閉じた状態セルヘルパを `lib/core/property.scm` 内に実装し、`lib/srfi/252.sld` からの `(srfi 158)` import を省略。
2. **非正規化数（subnormal）エッジ省略**: Proteus `<flonum>` は 10^-6 固定マイクロ単位表現（`lib/core/flonum.scm`、`5.0e-324` → `0.0`）であり IEEE 754 非正規化数を表現不可のため、`inexact-real-generator` のエッジ列から除外。
3. **59-bit signed fixnum 境界（`±2^58`）**: Issue 本文ドラフトの「62-bit」は誤記であり、実処理系（`lib/core/reader.scm`）に合わせて `*property-fixnum-max* = 288230376151711743 (2^58-1)`、`*property-fixnum-min* = -288230376151711744 (-2^58)`、`*property-bignum-pos* = 288230376151711744`、`*property-bignum-neg* = -288230376151711745` を先頭エッジに設定。
4. **`'random-source-state` キー名**: 旧 `'random-seed` を廃止し、SRFI 27/194 の `random-source-state-ref` / `random-source-state-set!` と直結する `'random-source-state` を記録。
5. **互換アリティ保持**: `test-property` 系 2/3/4 引数、`test-property-error-type` 3/4/5 引数、`exact-integer-generator` 0/2 引数、`char-generator` 0/2 引数、`string-generator` 0/1/2 引数、`symbol-generator` / `bytevector-generator` 0/1 引数を維持。
6. **AOT リンク対策 `%property-current-runner`**: `lib/core/property.scm` の `PROTEUS_LARGE_LIBS` 移設後、AOT オンデマンド展開時の `(test-runner-current)` 直接呼び出しが `proteus_fn_test_runner_current` 未定義参照となる問題（`make-parameter` 由来の `proteus_gvar_*` のみ存在）を、`test-runner-get` 経由の `%property-current-runner` ヘルパで回避。
7. **テスト・Makefile 修正**:
   - `tests/srfi/test_srfi_252.scm`: AOT LIR がクォート済み `#u8()` リテラルを拒否するため `(make-bytevector 0)` を使用。
   - `mk/test_runtime.mk`: `test_srfi_252` の 31 エクスポート一致チェックを POSIX `/bin/sh` 互換（一時ファイル `diff -u`、プロセス置換 `<(...)` 不使用、コメント除去先行 `sed`）に修正。

---

## 6. AU 再監査結果 / Systems Auditor Re-Audit

- **総合監査判定**: **`限定付適正`**（Critical: **0 件** / Major: **0 件** / Minor: **6 件** / Info: **4 件**）
- **監査制約**: 読み取り専用（静的精読）。付帯条件であった動的検証証跡紐づけ（§8）および本文仕様ドリフト解消（[M-6]）を本クローズ時に完了。
- **承認済み逸脱 6 項目**: すべて **「妥当（承認）」**。
- **既知の Minor フォローアップ留意点（[M-1]〜[M-5]）**:
  - [M-1] 2 引数版 `char-generator` のサロゲート領域（`#xD800..#xDFFF`）スキップ／検査
  - [M-2] 2 引数版 `char-generator` / `exact-integer-generator` の `low > high` 暗黙 swap の方針統一
  - [M-3] EOF 契約エラー（`contract-err`）再送出前に SRFI 64 `test-assert` 側で 1 件先行カウントされる挙動
  - [M-4] `test-property-skip` / `test-property-expect-fail` の SRFI 64 指定子リスト累積伸長（数千回規模のグループで $O(N^2)$）
  - [M-5] `max-length` に極大正確整数を指定した場合の防衛的上限ガイドライン（[Issue #1179](../../1179-implement-proteus-property-extensions-and-shrinker-integration.md) 連携）

---

## 7. 完了条件 / Success Criteria (DoD)

- [x] [`lib/srfi/252.sld`](../../../../lib/srfi/252.sld) が SRFI 252 公式仕様の全 31 シンボルのみを過不足なくエクスポートすること（欠落 0・非標準混入 0）
- [x] 全ジェネレータが SRFI 194 `current-random-source`（SRFI 27 基盤）と連携し、`parameterize` / `with-random-source` による決定論的・タスクローカル安全な再現性を持つこと
- [x] 各基本型ジェネレータが仕様準拠の先頭エッジケース列を決定論的に出力し、`max-len` 32 ハードクランプが撤廃されていること
- [x] `property-test-runner` が反例・試行回数・エラー情報を整形出力し、コアエンジンに `stdout` 直書きが残らないこと（`test-runner-null` 使用時に完全サイレント）
- [x] `lib/core/property.scm` が `PROTEUS_LARGE_LIBS` へ移設され、`aot-stdlib-baked-library-name?` から `252` が除外されていること（`64` は維持）
- [x] 全 31 シンボル・正例/負例・`test-property-expect-fail` 全入力失敗意味論を含む `make test_srfi_252` が 5 インタプリタモード + AOT ELF で 100% PASS し、`make test_mix_equation_property`, `make test_srfi_64`, `make test_srfi_194` も PASS すること
- [x] AU 再監査で Critical/Major 0 件（`限定付適正`・付帯条件解消済）を取得し、[`docs/ref_r7rs_compliance.md`](../../../ref_r7rs_compliance.md) が `◎` に更新され、`(features)` / `cond-expand` の `srfi-252` 公開根拠が確立されること
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `bash .githooks/pre-commit`, `./bootstrap.sh`（`stage2 == stage3`）, `make -j4 jit cng vm`, `make check_scheme_no_diff`, `make test_fast`, `make test_verify_regression` がすべて PASS すること

---

## 8. 検証結果 / Verification Results

| 検証項目 | コマンド | 結果 |
| :--- | :--- | :--- |
| S 式括弧整合リント | `make lint_sexpr` | PASS（506 ファイル） |
| リンタ単体テスト | `make test_lint_sexpr` | PASS（27/27） |
| Zero-Gauche 検証 | `make verify_zero_gauche` | PASS |
| R7RS トレーサビリティ | `make test_r7rs_traceability` | PASS（166 `.sld` + 64 `lib/core/*.scm`） |
| 3 段階ブートストラップ不動点 | `./bootstrap.sh` | PASS（Stage 0a/0b/0c 49/49、全 14 モジュール・stdlib・最終 ELF ビット完全一致 `stage2-modular == stage3-modular` SHA-256: `ff96ef67d7f15cd9e92eed22e9e288f59d39d9f7f218170be773621e5d6cdc10`、`proteus_stdlib.s`: `46dddf9ac4a7ea1ea6c301f3a8657706954304834cdd84045d76eda6a2056cbb`、`proteus_stdlib.o`: `09d531dd845a692f9c341415779b38c3bb20b39388db2653803c387c9313bc8a`、Smoke `42`） |
| バイナリ再ビルド | `make -j4 jit cng vm` | PASS（`bin/proteus`, `bin/proteus-cng`, `bin/proteus-vm`） |
| SRFI 252 総合・6 経路・31 定義 | `make test_srfi_252` | PASS（31 エクスポート一致 + AOT stdlib 全 6 グループ + 5 インタプリタモード + AOT ELF `--target=elf`） |
| Futamura `mix` プロパティテスト | `make test_mix_equation_property` | PASS（6/6） |
| SRFI 64 回帰 | `make test_srfi_64` | PASS（31/31: 28 passed, 1 xfail, 2 skipped） |
| SRFI 194 回帰 | `make test_srfi_194` | PASS（AOT stdlib 77/77 + 5 モード + AOT ELF） |
| SRFI 19/27 & M1 回帰 | `make test_srfi_19_27_m1` | PASS（4 モード + AOT ELF + M1 HTTP/1.1 Keep-Alive E2E） |
| Scheme コード生成不変性 | `make check_scheme_no_diff` | PASS（0 diff lines across 2 suites, baseline=`d16aab9`） |
| 高速回帰テスト群 | `make test_fast` | PASS |
| 統計回帰検証スイート | `make test_verify_regression` | PASS（73/73 assertions, 0 failed） |
| Pre-commit フック | `bash .githooks/pre-commit` | PASS（コミット直前に最終確認） |
