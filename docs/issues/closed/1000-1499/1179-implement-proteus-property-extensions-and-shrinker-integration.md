---
ID: 1179
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-20
---

# [FEAT/ENH] (proteus property) 実戦 PBT 拡張ライブラリ新設・構造対応自動 Shrinking 統合・PEG ファザー連携 (ID: 1179)

## 1. 概要 / Summary

Phase P2a として、厳格な標準準拠層 `(srfi 252)`（[Issue #1178](1178-complete-srfi-252-full-compliance-and-srfi194-integration.md)、完了済）から分離された **実戦プロパティベーステスト拡張層 `(proteus property)`** および **汎用構造対応縮小器 `(proteus property shrinker)`** を新設し、既存の縮小器・PEG ファザー資産を統合した。

- **`(proteus property)` ライブラリ新設（51 エクスポート）**:
  - `(srfi 252)` 公式全 31 シンボルを re-export し、シード/CI 制御 6 種・実戦ジェネレータ/コンビネータ/旧互換エイリアス 12 種・Shrinking 統合 2 種を追加。
  - `peg-grammar->generator` は PEG コンパイラ AST 依存のため `bin/proteus-vm` 側へ引き込まず、[`src/peg/fuzzer.scm`](../../../../src/peg/fuzzer.scm) 内に配置。
- **構造対応自動 Shrinking の昇格と一般化**:
  - 旧 `tests/compiler/shrinker.scm` を [`lib/core/shrink.scm`](../../../../lib/core/shrink.scm) / [`lib/proteus/property/shrinker.sld`](../../../../lib/proteus/property/shrinker.sld) へ昇格（旧ファイルは SSOT 化のため `git rm`）。
  - `shrink-vector`, `shrink-string`, `shrink-bytevector`, `shrink-value`, `shrink-args-tuple`, `shrink-failing-args` を追加。
  - `shrink-scalar-int` を $O(\log |n|)$ 二分探索縮小へ強化し、`%shrink-improved?` によるサイズ減少・整数絶対値減少の両対応と、`apply` ベースの `shrink-failing-args` を実装。
- **PEG 文法反転ファザーの SRFI 27 統一**:
  - [`src/peg/fuzzer.scm`](../../../../src/peg/fuzzer.scm) の重複 31-bit Xorshift32 を SRFI 27 `<random-source>` ベースへ統一（公開 `make-peg-rng`/`peg-rng-*` API 後方互換維持）し、`peg-grammar->generator` を追加。
- **既存 Workbench PBT の昇格**:
  - [`tests/workbench/test_mix_equation_property.scm`](../../../../tests/workbench/test_mix_equation_property.scm) を `(proteus property)` 公開コンビネータ（`exact-integer-range-generator`, `choose-from`, `property-random-seed-set!`）および試行開始 **前** 状態記録へ移行。

---

## 2. トレーサビリティ / Traceability

- 関連資料:
  - [テストおよび検証ガイド](../../../guide_testing.md)
  - [Issue #1175: SRFI 194 乱数データジェネレータの実装](1175-implement-srfi-194-random-data-generators.md)（完了済）
  - [Issue #1177: SRFI 252 致命的バグ修正・SRFI 64 ランナー整合・(import (srfi 252)) ロード破綻修復](1177-fix-srfi-252-critical-bugs-srfi64-integration-and-import.md)（完了済）
  - [Issue #1178: SRFI 252 公式全 31 エクスポート完全準拠化](1178-complete-srfi-252-full-compliance-and-srfi194-integration.md)（完了済・前提依存、AU Minor [M-5] 防衛的 `max-length` 指針反映済）
  - [Issue #1180: 数値タワー・Reader/Printer・Nanopass/LIR・Synapse 横断 PBT 展開](../../1180-expand-pbt-suites-across-numeric-tower-reader-compiler-and-synapse.md)（後続）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規作成ファイル
- [x] [`lib/core/shrink.scm`](../../../../lib/core/shrink.scm)（新規: 汎用構造対応シュリンカーコア）
- [x] [`lib/core/property_ext.scm`](../../../../lib/core/property_ext.scm)（新規: `(proteus property)` 実戦拡張コア）
- [x] [`lib/proteus/property.sld`](../../../../lib/proteus/property.sld)（新規: R7RS `(proteus property)` ライブラリ定義・51 エクスポート・`Traceability:` ヘッダ）
- [x] [`lib/proteus/property/shrinker.sld`](../../../../lib/proteus/property/shrinker.sld)（新規: R7RS `(proteus property shrinker)` ライブラリ定義・11 エクスポート・`Traceability:` ヘッダ）
- [x] [`tests/srfi/test_proteus_property.scm`](../../../../tests/srfi/test_proteus_property.scm)（新規: 拡張 API・縮小器・環境変数・1 発リプレイ検証テスト）
- [x] [`tests/srfi/test_proteus_property_import.scm`](../../../../tests/srfi/test_proteus_property_import.scm)（新規: 5 インタプリタモード + AOT ELF インポートテスト）

### 既存更新・削除ファイル
- [x] `tests/compiler/shrinker.scm`（`git rm`: `lib/core/shrink.scm` へ昇格・SSOT 化）
- [x] [`src/peg/fuzzer.scm`](../../../../src/peg/fuzzer.scm)（SRFI 27 `<random-source>` 内部統一・`peg-grammar->generator` 追加）
- [x] [`tests/compiler/test_self_dast.scm`](../../../../tests/compiler/test_self_dast.scm)（Group 5 `peg-grammar->generator` 検証追加）
- [x] [`tests/workbench/test_mix_equation_property.scm`](../../../../tests/workbench/test_mix_equation_property.scm)（`(proteus property)` 公開 API 昇格・試行開始前状態記録）
- [x] [`src/driver/interpreter_large_libs.scm`](../../../../src/driver/interpreter_large_libs.scm)（`(proteus property shrinker)` および `(proteus property)` 登録、`current-property-shrinker` パラメータ直接登録）
- [x] [`Makefile`](../../../../Makefile)（`.PHONY` への `test_proteus_property` 追加）
- [x] [`mk/sources.mk`](../../../../mk/sources.mk)（`PROTEUS_LARGE_LIBS` への `lib/core/shrink.scm`, `lib/core/property_ext.scm` 追加）
- [x] [`mk/build.mk`](../../../../mk/build.mk)（`proteus_jit_combined.scm` および `proteus_vm_combined.scm` 更新）
- [x] [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)（`test_self_dast_smoke`, `fuzz_self_dast_deep`, `test_sast_dast_advanced` [Stage 0c], `test_mix_equation_property`, `lint_sexpr` 更新）
- [x] [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk)（`test_proteus_property` ターゲット新設）
- [x] [`mk/test_suites.mk`](../../../../mk/test_suites.mk)（`test_scheme_shard_3` 更新・`test_proteus_property` を `TEST_PARALLEL_TARGETS` へ編入）
- [x] [`docs/guide_testing.md`](../../../guide_testing.md)（`(proteus property)`, `test-property/shrink`, `PROTEUS_PBT_*`, `max-length` 防衛指針, VM 浅いクロージャ橋渡し注記を追記）

---

## 4. 実装ノート・既知制約 / Implementation Notes & Known Limitations

- **`shrink-scalar-int` の二分探索化**: 単純な半減/±1 探索では整数要素縮小に多くのステップを要したため、`good = 0` / `bad = n` の二分探索（$O(\log |n|)$）へ改善し、`%shrink-improved?` ヘルパでサイズ減少と整数絶対値減少の双方を判定。
- **`shrink-failing-args` の `apply` 契約**: 多引数述語 `(lambda (xs s n) ...)` をそのまま渡せるよう、内部で `(lambda (cand-args) (apply fail-pred? cand-args))` でラップして `shrink-args-tuple` へ委譲。
- **VM の浅い `%vm-export-arg` 境界**: `src/vm/bytecode_vm.scm` の `%vm-export-arg` はトップレベル引数にある VM クロージャのみ自動ブリッジし、リスト／ペア内部にネストされた VM クロージャ（例: `weighted-generator` の `(cons weight (lambda () ...))`）はラップされない（`srfi 252` の `test-property` と同一の既存仕様）。ホットパス非干渉のため VM 本体は変更せず、`test_proteus_property_import.scm` では `(choose-from '(w))` を使用し、ガイド [`docs/guide_testing.md`](../../../guide_testing.md) に明記した。
- **AOT リンク・LIR 対策**: `%prop-ext-current-runner` は `test-runner-get` 経由、クォート済み `#u8()` 不使用、`abs` 不使用、`test_proteus_property` フラット AOT 結合パターンを採用。

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `(import (proteus property))` および `(import (proteus property shrinker))` が全 5 インタプリタモード + AOT ELF（`--target=elf`）で動作し、`make test_proteus_property` が 100% PASS すること
- [x] `test-property/shrink` が失敗時に最小化反例・元の反例・縮小ステップ数・再現状態/シードを報告し、成功時の追加実行コストが 0 であること
- [x] `src/peg/fuzzer.scm` の独自 Xorshift32 重複が廃止され SRFI 27 `<random-source>` ベースへ統一され、`peg-grammar->generator` が提供され、`make test_sast_dast_advanced`（Stage 0c）, `make test_self_dast_smoke`, `make test_scheme_shard_3` が 100% PASS すること
- [x] [`tests/workbench/test_mix_equation_property.scm`](../../../../tests/workbench/test_mix_equation_property.scm) が `(proteus property)` 公開 API を使用し、出力シード/状態で同一反例が 1 発再現でき、`make test_mix_equation_property` が 100% PASS すること
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `bash .githooks/pre-commit`, `./bootstrap.sh`（`stage2 == stage3`）, `make -j4 jit cng vm`, `make check_scheme_no_diff`, `make test_fast`, `make test_verify_regression` および関連テストがすべて PASS すること

---

## 6. 検証結果 / Verification Results

| 検証項目 | コマンド | 結果 |
| :--- | :--- | :--- |
| S 式括弧整合リント | `make lint_sexpr` | PASS（512 ファイル） |
| リンタ単体テスト | `make test_lint_sexpr` | PASS（27/27） |
| Zero-Gauche 検証 | `make verify_zero_gauche` | PASS |
| R7RS トレーサビリティ | `make test_r7rs_traceability` | PASS（168 `.sld` + 66 `lib/core/*.scm`） |
| 3 段階ブートストラップ不動点 | `./bootstrap.sh` | PASS（Stage 0a/0b/0c `test_sast_dast_advanced` 49/49、14 モジュール + stdlib + 最終 ELF 完全一致 `stage2-modular == stage3-modular` SHA-256: `ff96ef67d7f15cd9e92eed22e9e288f59d39d9f7f218170be773621e5d6cdc10`、`proteus_stdlib.s`: `46dddf9ac4a7ea1ea6c301f3a8657706954304834cdd84045d76eda6a2056cbb`、`proteus_stdlib.o`: `09d531dd845a692f9c341415779b38c3bb20b39388db2653803c387c9313bc8a`、Smoke `42`） |
| バイナリ再ビルド | `make -j4 jit cng vm` | PASS（`bin/proteus`, `bin/proteus-cng`, `bin/proteus-vm`） |
| `(proteus property)` 総合・6 経路 | `make test_proteus_property` | PASS（AOT stdlib 全 4 グループ + 5 インタプリタモード + AOT ELF `--target=elf`） |
| SRFI 252 回帰 | `make test_srfi_252` | PASS（31 エクスポート一致 + AOT stdlib + 5 モード + AOT ELF） |
| Futamura `mix` PBT | `make test_mix_equation_property` | PASS（6/6） |
| Self-DAST スモーク（PEG 生成器含む） | `make test_self_dast_smoke` | PASS（57/57） |
| 高度 SAST/DAST（Stage 0c） | `make test_sast_dast_advanced` | PASS（49/49） |
| Scheme Shard 3 | `make test_scheme_shard_3` | PASS（S3-LIR-C99 16/16） |
| SRFI 64 回帰 | `make test_srfi_64` | PASS（31/31: 28 passed, 1 xfail, 2 skipped） |
| SRFI 194 回帰 | `make test_srfi_194` | PASS（77/77 + 5 モード + AOT ELF） |
| Scheme コード生成不変性 | `make check_scheme_no_diff` | PASS（0 diff lines across 2 suites, baseline=`0c856d3`） |
| 高速回帰テスト群 | `make test_fast` | PASS |
| 統計回帰検証スイート | `make test_verify_regression` | PASS（73/73 assertions, 0 failed） |
| Pre-commit フック | `bash .githooks/pre-commit` | PASS（コミット直前に最終確認） |
