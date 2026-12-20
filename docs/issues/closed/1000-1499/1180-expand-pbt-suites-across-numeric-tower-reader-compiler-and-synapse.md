---
ID: 1180
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-20
---

# [FEAT/ENH] 数値タワー・Reader/Printer・Nanopass/LIR・Synapse 横断プロパティベーステストスイートの本格展開 (ID: 1180)

## 1. 概要 / Summary

Phase P2b として、`(srfi 252)`（[Issue #1178](1178-complete-srfi-252-full-compliance-and-srfi194-integration.md)、完了済）および `(proteus property)`（[Issue #1179](1179-implement-proteus-property-extensions-and-shrinker-integration.md)（完了済））を活用し、ROI の高い Proteus コアサブシステム横断でプロパティベーステスト（PBT）スイートを本格展開する。

1. **数値タワー PBT**: **59-bit reader 昇格境界（`±2^58`）** および **62-bit native fixnum 境界（`±2^61`）**、Bignum 30-bit limb（`radix = 2^30`, `*bignum-max-limbs* = 4096`）繰上り/借用/正規化、Proteus `<flonum>` 特殊値（`-0.0`, `+inf.0`, `-inf.0`, `+nan.0`, `1.0e-6`, `DBL_MAX`）、`lib/core/ieee754.scm` binary64 ビットレベル変換（非正規化数含む）、正確有理数/有理複素数の代数的法則・`exact`/`inexact` 伝播・`floor/` 恒等式・`number->string`↔`string->number` ラウンドトリップ。
2. **Reader / Printer / Unicode PBT**: `#\null`・制御文字・エスケープ・UTF-8 マルチバイト・空シンボル `||`・数値様シンボル・長大文字列/バイトベクタ（`> 32B` / `> 4KB`）・ドット対・循環/共有構造（`write-shared`）を含む `read`↔`write` ラウンドトリップ。
3. **Nanopass / LIR 意味保存差分 PBT**: スコープ整合 AST 生成＋構造対応自動 Shrinking（`test-property/shrink`）による `eval-core-anf` vs LIR VM vs AOT の 3 系統差分検証。
4. **Synapse 並行ランタイム状態遷移 PBT**: タスクローカル `current-random-source` 隔離下でのキュー/チャネル/スケジューラ操作列生成・決定論的リプレイ・`shrink-ddmin-list` 最小化。

---

## 2. トレーサビリティ ＆ セキュリティ要件 / Traceability & Security

- 関連資料:
  - [テストおよび検証ガイド](../../../guide_testing.md)
  - [Issue #1175: SRFI 194 乱数データジェネレータの実装](1175-implement-srfi-194-random-data-generators.md)（完了済）
  - [Issue #1178: SRFI 252 公式全 31 エクスポート完全準拠化](1178-complete-srfi-252-full-compliance-and-srfi194-integration.md)（完了済）
  - [Issue #1179: (proteus property) 実戦 PBT 拡張・Shrinker 統合](1179-implement-proteus-property-extensions-and-shrinker-integration.md)（完了済・前提依存）
  - [Issue #1184: `bin/proteus` / `bin/proteus-vm` モジュラー分割ビルド ＆ ライブラリプロファイル](1184-modularize-proteus-interpreter-build-and-add-lib-profiles.md)（完了済：`minimal` プロファイル互換性考慮）
  - [Issue #1185: リスト/ペア内ネスト `%vm-closure` の AOT ホスト呼び出し不具合](../../1185-fix-vm-export-arg-nested-vm-closure-in-aot-host-calls.md)（本 Issue で発見・起票）
  - [Issue #1186: `write` 文字切り詰め・シンボル `|...|` エスケープ未実装不具合](../../1186-fix-printer-write-char-null-unicode-and-symbol-bar-escaping.md)（本 Issue で発見・起票）

### セキュリティ・リソース上限要件（CWE-20 / CWE-400 / CWE-674 / CWE-835）

- **環境変数入力検証（CWE-20）**: `PROTEUS_PBT_SEED` / `PROTEUS_PBT_RUNS` / `PROTEUS_PBT_DEEP` のパース・検証は [`lib/core/property_ext.scm`](../../../../lib/core/property_ext.scm)（`(proteus property)`）の `pbt-env-seed` / `pbt-env-runs` / `pbt-deep-mode?` に一元化し、不正値（非整数・負値・0 以下の試行数等）はフェイルクローズエラーで即時停止する。
- **AST 再帰深度・評価燃料上限（CWE-674 / CWE-835）**: `tests/compiler/test_nanopass_pbt.scm` のランダム AST 生成器は最大深度・ノード数を厳格にクランプし、`eval-core-anf-value`（`*ctfe-default-step-limit*` / `*ctfe-default-depth-limit*`）および `eval-lir-dast-oracle` の燃料上限（`fuel`）を常に有限値に設定して非停止・スタック枯渇を防ぐ。
- **操作列長・タスク数上限（CWE-400）**: `tests/concurrency/test_synapse_state_pbt.scm` のランダム操作列長は Tier 1 `<= 64` / Deep `<= 256`、タスク数・チャネル容量も有界上限内に制限し、メモリ膨張・ハングアップを防ぐ。
- **文字列・バイトベクタ長上限（CWE-400）**: `tests/r7rs/test_reader_printer_pbt.scm` のランダム生成文字列・バイトベクタ長は `<= 8192 B` に制限し、循環・共有構造の比較は訪問済みテーブル付きグラフ同型比較ヘルパで行い、素朴な `equal?` による無限再帰（CWE-674）を回避する。

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新規作成ファイル
- [x] [`tests/runtime/test_numeric_tower_pbt.scm`](../../../../tests/runtime/test_numeric_tower_pbt.scm)（新規: 数値タワー PBT）
- [x] [`tests/r7rs/test_reader_printer_pbt.scm`](../../../../tests/r7rs/test_reader_printer_pbt.scm)（新規: Reader / Printer / Unicode / `write-shared` PBT）
- [x] [`tests/compiler/test_nanopass_pbt.scm`](../../../../tests/compiler/test_nanopass_pbt.scm)（新規: Nanopass / LIR 3 系統意味保存差分 PBT）
- [x] [`tests/concurrency/test_synapse_state_pbt.scm`](../../../../tests/concurrency/test_synapse_state_pbt.scm)（新規: Synapse 状態遷移 PBT — AOT ハーネス実行）

### 既存更新ファイル
- [x] [`Makefile`](../../../../Makefile)（`.PHONY`・`test_pbt_smoke`, `fuzz_pbt_deep` 公開ターゲット登録）
- [x] [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk)（`test_numeric_tower_pbt`, `test_reader_printer_pbt`, `test_synapse_state_pbt`）
- [x] [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)（`test_nanopass_pbt`, `lint_sexpr` 対象への全 4 新規ファイル追加）
- [x] [`mk/test_suites.mk`](../../../../mk/test_suites.mk)（`test_pbt_smoke`, `fuzz_pbt_deep`, `TEST_PARALLEL_TARGETS` 編入）
- [x] [`docs/guide_testing.md`](../../../guide_testing.md)（2 段階実行モデル・再現コマンド追記）

---

## 4. 実行時間・決定論性・運用設計 / CI Budget, Determinism & Triage Policy

1. **2 段階実行モデル**:
   - **Tier 1（PR スモーク — `make test_pbt_smoke`、`TEST_PARALLEL_TARGETS` 編入）**:
     - 固定決定論シード、`runs=40..50`（SRFI 252 先頭エッジケース列により少数試行でも境界を確実に網羅）。
     - ポータブルな `(import (proteus property))` スイート（数値タワー・Reader/Printer）は Issue #1185（ネスト `%vm-closure` 未ラップ）回避と高速ネイティブ実行を兼ねて `./bin/proteus-cng` で実行（`0.33s` + `0.60s`）。コンパイラパス差分（`test_nanopass_pbt`）は `$(RUN_SCHEME)` + `./bin/proteus-cng` 第 3 系統で実行し、Synapse 状態遷移検証は AOT ハーネス（`0.004s`）＋ `./bin/proteus-vm` SRFI 18 RNG 隔離検証（`0.003s`）で実行する。
   - **Tier 2（Deep 探索 — `PROTEUS_PBT_DEEP=1 make fuzz_pbt_deep`）**:
     - `runs=300..1000`、`sys-getrandom`（3 引数 `(sys-getrandom bv 4 0)`）で生成した探索シードを実行開始時にバナー表示し、`PROTEUS_PBT_SEED=<seed>` で 1 発再現可能とする。
     - マルチエンジン差分比較（`eval-in-language 'L_core` vs `eval-lir-dast-oracle` vs `./bin/proteus-cng`）＋ `test-property/shrink` による自動最小化を実行する。
2. **バグトリアージ規約**:
   - PBT 展開中に発見されたコンパイラ・ランタイムの既存バグは、最小化反例と再現シードを添えて個別 Bug Issue として起票し、本 Issue と相互リンクする（本 Issue に無関係な修正を混在させない）。
3. **Proteus ランタイム固有制約（#1175 / #1178 / #1184 教訓）**:
   - `<flonum>` は `10^-6` micro 単位固定精度（[`lib/core/flonum.scm`](../../../../lib/core/flonum.scm)）であり、`< 10^-6` の IEEE 754 非正規化数は `0.0` に丸められる。テスト内の許容誤差・リテラルは `>= 1.0e-5` を用い、binary64 非正規化数は [`lib/core/ieee754.scm`](../../../../lib/core/ieee754.scm) のビット変換層で独立検証する。
   - `abs` は stdlib / VM の単体環境で未定義になり得るため、`(scheme base)` import 下またはローカルヘルパ経由で呼び出す。
   - AOT コンパイル対象となるテストではクォート済み `#u8()` リテラルを使用せず、`make-bytevector` で動的に生成する。
   - [`src/runtime/concurrency/channel.scm`](../../../../src/runtime/concurrency/channel.scm) は `(include "src/runtime/concurrency/futex.scm")` および `%raw-store!` を直接参照するため、Synapse データ構造 PBT は `./bin/proteus-vm` ではなく既存の AOT テストハーネス（`test_scheduler` / `test_concurrency_harness` と同型）でリンク実行する。

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1180-expand-pbt-suites-across-numeric-tower-reader-compiler-and-synapse`

### Step 1: `tests/runtime/test_numeric_tower_pbt.scm`（数値タワー PBT）
- **実行形態**: `./bin/proteus-cng`（`(import (scheme base) (scheme complex) (scheme inexact) (scheme process-context) (scheme write) (srfi 64) (proteus property))`）。
- **使用ジェネレータ**（[`lib/proteus/property.sld`](../../../../lib/proteus/property.sld)）: `fixnum-boundary-generator`, `bignum-generator`, `ieee754-flonum-generator`, `exact-integer-range-generator`, `exact-rational-generator`, `exact-complex-generator`, `inexact-real-generator`。
- **binary64 非正規化数層**: [`lib/core/ieee754.scm`](../../../../lib/core/ieee754.scm) の `ieee754-pack-double`, `ieee754-unpack-double`, `ieee754-subnormal?`, `ieee754-nan?`, `ieee754-infinite?`, `string->ieee754-u64`, `ieee754-u64->string`, `ieee754-u64->hex-string`, `hex-string->ieee754-u64` を `test_numeric_tower_pbt` の第 2 ステップで直接検証（厳格 R7RS import モードと分離）。

### Step 2: `tests/r7rs/test_reader_printer_pbt.scm`（Reader / Printer / Unicode PBT）
- **実行形態**: `./bin/proteus-cng`（`(import (scheme base) (scheme process-context) (scheme read) (scheme write) (srfi 64) (proteus property))`）。
- **使用 API・ジェネレータ**: `open-output-string`, `get-output-string`, `open-input-string`, `read`, `write`, `write-simple`, `write-shared`（[`lib/core/printer.scm`](../../../../lib/core/printer.scm) の 2 パス SRFI 38 `#0=...`/`#0#` 実装）、`unicode-char-generator`, `sexpr-generator`, `string-generator`, `symbol-generator`, `bytevector-generator`。
- **検証項目**: 制御文字/エスケープ/UTF-8 文字列、識別子シンボル、長大文字列/バイトベクタ（`> 32B` / `> 4KB`、`<= 8192 B`）、ドット対、ネスト S 式、循環リスト・自己参照ベクタ・共有 DAG（`write-shared` + 訪問済み連想表付きグラフ同型比較ヘルパ `%rp-graph-iso?`）。既知バグ [Issue #1186](../../1186-fix-printer-write-char-null-unicode-and-symbol-bar-escaping.md) の文字切り詰め（`#\null` / `code >= 256`）および `|...|` エスケープシンボルは `test-expect-fail` で追跡。

### Step 3: `tests/compiler/test_nanopass_pbt.scm`（Nanopass / LIR 意味保存差分 PBT）
- **実行形態**: [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk) の `test_nanopass_pbt` で `build/compiler_passes.scm`, `src/vm/lir_interpreter.scm`, `lib/core/{random,random_gen,property,shrink,property_ext}.scm`, `tests/compiler/test_nanopass_pbt.scm` を結合し `$(RUN_SCHEME)` で実行＋代表 4 AST（`letrec`/クロージャ含む）の `./bin/proteus-cng` 第 3 系統一致を確認。
- **検証オラクル**: `eval-in-language 'L_core` vs `run-pass-pipeline` → `eval-lir-dast-oracle`（`%call-closure` 等リファレンス LIR VM 未実装命令は安全スキップ・件数出力）＋ `shrink-sexpr` 動作確認。

### Step 4: `tests/concurrency/test_synapse_state_pbt.scm`（Synapse 並行ランタイム状態遷移 PBT）
- **実行形態（2 経路分離）**:
  - **AOT 状態遷移ハーネス**: [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk) で `build/test_synapse_state_pbt` をビルド・実行（Queue / Chase-Lev Deque / Bounded Channel［クローズ時送信エラー契約含む］/ Work-Stealing Scheduler + `shrink-ddmin-list` 最小化）。
  - **タスクローカル RNG 隔離検証**: `./bin/proteus-vm` 上で `(import (scheme base) (scheme write) (srfi 18) (srfi 27) (srfi 194) (proteus property))` の 2 スレッド `current-random-source` 決定論リプレイ隔離を検証。

### Step 5: Makefile / CI 編入 & ガイド更新
- [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk), [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk), [`mk/test_suites.mk`](../../../../mk/test_suites.mk), [`Makefile`](../../../../Makefile), [`docs/guide_testing.md`](../../../guide_testing.md) を更新済み。

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] 数値タワー・Reader/Printer・Nanopass/LIR・Synapse の 4 領域 PBT スイートが固定シードで決定論的に 100% PASS すること
- [x] 通常 PR モード（`make test_pbt_smoke`）が `TEST_PARALLEL_TARGETS` に編入され、ネイティブ 3 スイート計 `< 1s`（`gosh` 108k 行起動込み並列計 `~4.5s`）で高速実行できること
- [x] `PROTEUS_PBT_DEEP=1 make fuzz_pbt_deep` が高試行数・探索シードバナー付きで正常実行でき、出力シード（`PROTEUS_PBT_SEED=<seed>`）で再現できること
- [x] 検出された既存バグがある場合は最小化反例・シード付きの個別 Bug Issue として起票・トレーサビリティ連携されていること（[Issue #1185](../../1185-fix-vm-export-arg-nested-vm-closure-in-aot-host-calls.md)・[Issue #1186](../../1186-fix-printer-write-char-null-unicode-and-symbol-bar-escaping.md) 起票済）
- [x] `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`, `bash .githooks/pre-commit`, `./bootstrap.sh`（`stage2 == stage3`）, `make -j4 jit cng vm`, `make check_scheme_no_diff`, `make test_fast`, `make test_verify_regression` がすべて PASS すること

---

## 7. 検証結果 / Verification Results

### 7.1 PBT スイート実測結果

| Suite | 実行経路 | Tier 1 (`test_pbt_smoke`) | Tier 2 (`fuzz_pbt_deep`, `runs=100`) | 時間 (Tier 1) |
| :--- | :--- | :--- | :--- | ---: |
| **`test_numeric_tower_pbt`** | `./bin/proteus-cng` | **15/15 PASS** + `ieee754 binary64` PASS | `seed=2011029622` **15/15 PASS** + `ieee754` PASS | `0.333s` + `0.021s` |
| **`test_reader_printer_pbt`** | `./bin/proteus-cng` | **11/11 PASS**（内 2 件 `#1186` XFAIL） | `seed=1035486871` **11/11 PASS** | `0.599s` |
| **`test_synapse_state_pbt`** | AOT ELF + `./bin/proteus-vm` | **5/5 PASS** + SRFI 18 RNG 隔離 PASS | `seed=1183663791` `max-ops=256` **5/5 PASS** | `0.004s` + `0.003s` |
| **`test_nanopass_pbt`** | `$(RUN_SCHEME)` + `./bin/proteus-cng` | **2/2 PASS** (`checked=39/40`) + 3rd-leg **4/4 PASS** | `runs=100` (`checked=99/100`) **2/2 PASS** | `~4.1s` |

- `make -j4 test_pbt_smoke` 並列総時間: **`5.470s`**（`test_synapse_state_pbt` 初回ビルド含む。ネイティブ 3 スイート実行自体は合計 `< 1.0s`）。
- シード再現確認: `PROTEUS_PBT_SEED=2011029622 PROTEUS_PBT_RUNS=100 make test_numeric_tower_pbt` → **15/15 PASS**。

### 7.2 検出・起票した既存バグ（バグトリアージ規約準拠）

- [Issue #1185](../../1185-fix-vm-export-arg-nested-vm-closure-in-aot-host-calls.md): `bin/proteus-vm` / `bin/proteus` でリスト/ペア内ネスト `%vm-closure` を AOT ホスト手続きへ渡すと `procedure?` が `#f` を返す不具合（`test_numeric_tower_pbt` 作成時に検出）。
- [Issue #1186](../../1186-fix-printer-write-char-null-unicode-and-symbol-bar-escaping.md): [`lib/core/printer.scm`](../../../../lib/core/printer.scm) の `write` が `#\null` / `code >= 256` 文字を下位 8bit に切り詰める不具合、および要エスケープシンボルの `|...|` クォート未実装（`test_reader_printer_pbt` シード `118002` で検出、`test-expect-fail` で追跡中）。

### 7.3 品質ゲート結果

- `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability verify_compiler_kernel_boundary verify_kernel_boundary check_scheme_no_diff`: **PASS**（522 ファイル, 27 テスト, 168 `.sld` + 67 `.scm`, `nm` Net+Workbench `0`, `0 diff` baseline=`2246cc9`）。
- `./bootstrap.sh`: **PASS**（`stage2-modular == stage3-modular`, SHA-256 `ef464a89b7da5b75176495e5622b140af98953721b0917cb9ea632ada0bc5b33`）。
- `make -j4 jit cng vm`: **PASS**。
- `make test_fast`: **PASS**（3/3 層）。
- `make test_verify_regression`: **73/73 PASS**。
- `bash .githooks/pre-commit`: **PASS**。
