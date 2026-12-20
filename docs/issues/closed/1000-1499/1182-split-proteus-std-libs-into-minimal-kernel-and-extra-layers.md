---
ID: 1182
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-20
---

# [FEAT/ENH] PROTEUS_STD_LIBS の最小カーネル層／拡張標準層 2 層分割によるコンパイラ ＆ 3-Stage Bootstrap ビルド軽量化 (ID: 1182)

## 1. 概要 / Summary

現在 [`src/driver/entries/stdlib_entry.scm`](../../../../src/driver/entries/stdlib_entry.scm) および [`src/driver/entries/stdlib_gc_entry.scm`](../../../../src/driver/entries/stdlib_gc_entry.scm) は `PROTEUS_STD_LIBS` 全 34 ファイル（17,988 行）を単一の `build/proteus_stdlib.o`（2.1 MB, `.text` 1.24 MB） / `build/proteus_stdlib_gc.o`（3.8 MB）へ一括コンパイルしている。

ELF 実測（`nm`）および `.text` 推移閉包解析の結果、以下が確定した：
- Scheme コンパイラ（14 モジュール `MODULAR_COMPILER_OBJS`）が `build/proteus_stdlib.o` から参照する直接シンボルは **125 個**、C99 コンパイラ（`C_DRIVER_OBJS` 追加 4 モジュール）による追加分は **29 個**、推移閉包全体でも **360 / 2,998 シンボル**のみである。
- 既存の `PROTEUS_STD_LIBS`（34 ファイル・17,988 行）のうち、コンパイラ群および `build/lint_sexpr` が実際に必要とする **Layer 0（`PROTEUS_KERNEL_LIBS`）は 16 ファイル・9,461 行**のみであり、残る **Layer 1（`PROTEUS_STD_EXTRA_LIBS` 14 ファイル + `PROTEUS_RUNTIME_LIBS` 4 ファイル = 18 ファイル・8,527 行、全体の 47.4%）** は一切参照されていない。
- ただし事前調査により、[`src/core/eval_in_language.scm`](../../../../src/core/eval_in_language.scm#L4854) が 1 箇所だけ `(%r7rs-env-mutable? env)`（[`lib/core/eval.scm`](../../../../lib/core/eval.scm#L62) の 1 行関数 `(vector-ref env 4)`）を呼び出しており、これが `build/compiler_base_runtime.o` に `U proteus_gvar__pctr7rs_env_mutable_p` を生じさせる唯一の `eval.scm` 結合点であることが判明した。

本 Issue ではこの 1 行結合を解消したうえで、`PROTEUS_STD_LIBS` を以下の 2 層構成へ分割する：
- `PROTEUS_KERNEL_LIBS`（16 ファイル・9,461 行）からコンパイラ／ブートストラップ専用の `build/proteus_kernel_stdlib.o`（`(!gc none)`）および AOT ツール向け `build/proteus_kernel_stdlib_gc.o`（GC 有効）を生成する。
- `proteus-boot` / `proteus-modular` / `proteus-fast` / `proteus-cc` / 3-stage bootstrap（`stage{1,2,3}-modular`・`scheme-stage{1,2,3}`）および `build/lint_sexpr` を `proteus_kernel_stdlib*.o` に切り替える（3-stage bootstrap 1 回あたり 8,527 行 × 3 = **25,581 行**の再コンパイルを削減）。
- 一方、一般 AOT ユーザーコード（`--target=elf` / `driver.scm`）および [`mk/test_runtime.mk`](../../../../mk/test_runtime.mk) の既存テスト群（`test_promise`, `test_format`, `test_sort`, `test_srfi_64`, `test_gc_*` 等）が直接リンクする `build/proteus_stdlib.o` / `build/proteus_stdlib_gc.o` は `PROTEUS_STD_LIBS = $(PROTEUS_KERNEL_LIBS) $(PROTEUS_STD_EXTRA_LIBS) $(PROTEUS_RUNTIME_LIBS)` のフル構成として後方互換を維持し（ユーザー AOT 側の細分化は [Issue #1150](../../1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md) / [Issue #1183](../../1183-enable-per-function-text-sections-and-gc-sections-tree-shaking.md) へ委譲）、回帰リスクを最小化する。

---

## 2. 静的依存解析結果（ELF 実測ベース確定分類） / Static Dependency Classification

### Layer 0: `PROTEUS_KERNEL_LIBS`（コンパイラ＆最小 AOT ツール必須 — 16 ファイル・9,461 行）

| ファイル | 行数 | 主な必要根拠（直接／推移依存） |
| --- | ---: | --- |
| [`lib/core/posix.scm`](../../../../lib/core/posix.scm) | 1,211 | `command-line`, `exit`, `file-exists?`, `delete-file`, `get-environment-variable`, `sys-*`, `process-exec` |
| [`lib/core/list.scm`](../../../../lib/core/list.scm) | 821 | `apply`, `list?`, `caaddr`〜`cdddar` 等リスト基盤 |
| [`lib/core/predicates.scm`](../../../../lib/core/predicates.scm) | 213 | `%exact?`, `%inexact?`, `%integer?`, `%number?`, `%real?` |
| [`lib/core/bignum.scm`](../../../../lib/core/bignum.scm) | 789 | [`lib/core/math.scm`](../../../../lib/core/math.scm) からの推移依存（`bignum-div-rem` 等） |
| [`lib/core/math.scm`](../../../../lib/core/math.scm) | 1,274 | 四則・`expt`・`round`・`modulo`・`quotient`・C99 三角／指数／対数関数 |
| [`lib/core/char.scm`](../../../../lib/core/char.scm) | 180 | `char-alphabetic?`, `char-downcase`, `char-whitespace?` |
| [`lib/core/string.scm`](../../../../lib/core/string.scm) | 1,392 | `substring`, `string-append2`, `number->string`, `string->number-core` 等 |
| [`lib/core/port.scm`](../../../../lib/core/port.scm) | 1,117 | `*stdin-port*`, `*stdout-port*`, `open-input-file`, `port-read*`, `port-write*` 等 |
| [`lib/core/printer.scm`](../../../../lib/core/printer.scm) | 396 | `port-write`, `port-display`, `port-newline` |
| [`lib/core/reader.scm`](../../../../lib/core/reader.scm) | 992 | `port-read` 推移依存（`proteus-is-delimiter?` 等） |
| [`lib/core/equality.scm`](../../../../lib/core/equality.scm) | 103 | `char<=?`, `char>=?`, `char<?`, `char>?` 等 |
| [`lib/core/bytevector.scm`](../../../../lib/core/bytevector.scm) | 173 | [`lib/core/port.scm`](../../../../lib/core/port.scm)（`bytevector-copy-range`）・[`lib/core/equality.scm`](../../../../lib/core/equality.scm)（`bytevector=?`）・`build/lint_sexpr.o` が使用 |
| [`lib/core/vector.scm`](../../../../lib/core/vector.scm) | 244 | `list->vector`, `vector->list-range` |
| [`lib/core/exception.scm`](../../../../lib/core/exception.scm) | 127 | `*proteus-fuel-limit*` および例外ハンドラ基盤 |
| [`lib/core/bitwise.scm`](../../../../lib/core/bitwise.scm) | 352 | `arithmetic-shift`, `bitwise-not`, `bitwise-xor` |
| [`lib/core/continuation.scm`](../../../../lib/core/continuation.scm) | 77 | [`src/core/pass_manager.scm`](../../../../src/core/pass_manager.scm#L2475)（`dynamic-wind`）・[`src/core/eval_in_language.scm`](../../../../src/core/eval_in_language.scm#L2870)（`call-with-current-continuation`）が使用 |

### Layer 1: コンパイラ非依存（`PROTEUS_STD_EXTRA_LIBS` 14 ファイル + `PROTEUS_RUNTIME_LIBS` 4 ファイル = 18 ファイル・8,527 行・47.4%）

| ファイル | 行数 | 非依存確認メモ |
| --- | ---: | --- |
| [`lib/core/eval.scm`](../../../../lib/core/eval.scm) | 3,605 | [`src/core/eval_in_language.scm`](../../../../src/core/eval_in_language.scm#L4854) の 1 行結合解除後に完全非依存 |
| [`lib/core/gc.scm`](../../../../lib/core/gc.scm) | 1,152 | GC コレクタ本体（`proteus_fn_gc_reclaim_if_over_excl` は [`src/backends/x86_64/141_backend_x86_gc.scm`](../../../../src/backends/x86_64/141_backend_x86_gc.scm#L2372) が直接出力するためコンパイラ非依存） |
| [`lib/core/test.scm`](../../../../lib/core/test.scm) | 795 | テストランナー（SRFI 64） |
| [`lib/core/hashtable.scm`](../../../../lib/core/hashtable.scm) | 589 | コンパイラは [`src/core/helpers.scm`](../../../../src/core/helpers.scm) 独自ハッシュ表を使用 |
| [`lib/core/comparator.scm`](../../../../lib/core/comparator.scm) | 549 | コンパイラ未参照 |
| [`lib/core/ieee754.scm`](../../../../lib/core/ieee754.scm) | 452 | コンパイラ未参照 |
| [`lib/core/format.scm`](../../../../lib/core/format.scm) | 345 | コンパイラ未参照 |
| [`lib/core/sort.scm`](../../../../lib/core/sort.scm) | 265 | コンパイラ未参照 |
| [`lib/core/check.scm`](../../../../lib/core/check.scm) | 172 | テスト補助（SRFI 78） |
| [`lib/core/ephemeron.scm`](../../../../lib/core/ephemeron.scm) | 70 | コンパイラ未参照 |
| [`lib/core/parameter.scm`](../../../../lib/core/parameter.scm) | 66 | コンパイラ未参照 |
| [`lib/core/promise.scm`](../../../../lib/core/promise.scm) | 50 | コンパイラ未参照 |
| [`lib/core/box.scm`](../../../../lib/core/box.scm) | 28 | コンパイラ未参照 |
| [`lib/core/values.scm`](../../../../lib/core/values.scm) | 24 | コンパイラ未参照 |
| `src/runtime/{gc,io,printer,entry}.scm`（[`PROTEUS_RUNTIME_LIBS`](../../../../mk/sources.mk#L4)） | 365 | スタンドアロン実行時エントリ／ランタイム（`proteus_stdlib*.o` のみで維持） |

---

## 3. トレーサビリティ ＆ セキュリティ／信頼境界評価 / Traceability & Security Analysis

- 関連資料:
  - [DSN-33-12: 階層型パス ＆ 分割コンパイル基盤](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-31: Zero-libc Pure Scheme Bare-Metal Runtime](../../../designs/DSN-33-31-proteus_zero_libc_pure_scheme_bare_metal_runtime.md)
  - [Issue #1147: 段階 1 `.sld` SSOT 登録表自動生成 (関連)](../../1147-unify-builtin-library-registry-ssot-from-sld.md)
  - [Issue #1150: 段階 3 ライブラリ単位 `.ubc`/`.ucng` キャッシュ ＆ AOT 分割 `.o` リンク (関連)](../../1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md)
  - [Issue #1151: 段階 4 カーネル ABI バージョニング ＆ カーネル層境界確立 (後続統合)](../../1151-add-kernel-abi-versioning-declarative-jit-intrinsics-and-full-library-decoupling.md)
  - [Issue #1183: 関数単位セクション ＆ `--gc-sections` Tree-Shaking 実効化 (後続)](../../1183-enable-per-function-text-sections-and-gc-sections-tree-shaking.md)
  - [Issue #1184: `bin/proteus` モジュラー分割ビルド化 ＆ ライブラリ埋め込みプロファイル導入 (関連)](../../1184-modularize-proteus-interpreter-build-and-add-lib-profiles.md)

### セキュリティ・TCB 影響評価

- **攻撃面／TCB 縮小**: 動的評価器・ファイルシステム `.sld` ローダを含む [`lib/core/eval.scm`](../../../../lib/core/eval.scm)（3,605 行）やテストハーネス（[`lib/core/test.scm`](../../../../lib/core/test.scm), [`lib/core/check.scm`](../../../../lib/core/check.scm)）を AOT コンパイラ本体バイナリ（`proteus-boot` / `proteus-modular` / `proteus-cc`）から完全除去し、コンパイラの TCB（Trusted Computing Base）と攻撃面を大幅に縮小する。
- **範囲外アクセス防御（CWE-129）**: [`src/core/eval_in_language.scm`](../../../../src/core/eval_in_language.scm#L4854) における `(%r7rs-env-mutable? env)` 置換では、単なる `(vector-ref env 4)` ではなく `(and (vector? env) (>= (vector-length env) 5) (vector-ref env 4))` として型・境界検査を明示付与し、R7RS 環境ベクタに対する既存挙動と完全等価を保ちつつ不正入力を安全に弾く。
- **依存逆流の自動遮断**: 静的境界ゲート `make verify_compiler_kernel_boundary` を新設し、将来の変更でコンパイラが Layer 1 シンボルへ逆依存するリグレッションを CI で自動遮断する。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

### 変更・新規作成対象

- [x] [`src/core/eval_in_language.scm`](../../../../src/core/eval_in_language.scm)（L4854: `%r7rs-env-mutable?` の 1 行脱結合）
- [x] [`mk/sources.mk`](../../../../mk/sources.mk)（`PROTEUS_KERNEL_LIBS` / `PROTEUS_STD_EXTRA_LIBS` 分離定義、`PROTEUS_STD_LIBS` 後方互換合成）
- [x] [`src/driver/entries/stdlib_kernel_entry.scm`](../../../../src/driver/entries/stdlib_kernel_entry.scm)（新規: `(!gc none)` + Layer 0 16 ファイル）
- [x] [`src/driver/entries/stdlib_kernel_gc_entry.scm`](../../../../src/driver/entries/stdlib_kernel_gc_entry.scm)（新規: GC 有効 + Layer 0 16 ファイル）
- [x] [`src/driver/entries/compiler_entry.scm`](../../../../src/driver/entries/compiler_entry.scm)（`test_split_link` / `test_onestep_compile` 検証で判明した既存ドリフト 31 ファイルを `$(PASSES)` 99 ファイルと完全同期）
- [x] [`mk/build.mk`](../../../../mk/build.mk)（`build/proteus_kernel_stdlib.{s,o}`, `build/proteus_kernel_stdlib_gc.{s,o}` 追加、`MODULAR_COMPILER_OBJS`・`build/proteus-fast`・`C_DRIVER_OBJS`・`build/lint_sexpr` を kernel stdlib へ切替）
- [x] [`mk/bootstrap.mk`](../../../../mk/bootstrap.mk)（`stage{1,2,3}_proteus_kernel_stdlib.{s,o}` 化、`stage{1,2,3}-modular` および `bootstrap_verify_modular` 更新）
- [x] [`bootstrap.sh`](../../../../bootstrap.sh)（`--modular` 固定点検証 `stage{1,2,3}_proteus_kernel_stdlib.{s,o}` および `--split-link` 経路 `build/proteus_kernel_stdlib.o` 更新、Stage 3 スモーク用 `build/proteus_stdlib_gc.o` 生成は維持）
- [x] [`mk/test_compiler.mk`](../../../../mk/test_compiler.mk)（`build/scheme-stage{1,2,3}` の依存を `build/proteus_kernel_stdlib.o` へ更新、`lint_sexpr` 対象へ新規エントリ 2 本を追加、`verify_compiler_kernel_boundary` ターゲット新設）
- [x] [`Makefile`](../../../../Makefile)（`.PHONY` へ `verify_compiler_kernel_boundary` 追加）
- [x] [`tests/compiler/test_pure_bootstrap.sh`](../../../../tests/compiler/test_pure_bootstrap.sh)（L164–169: 固定点検証対象を `proteus_kernel_stdlib.{s,o}` へ更新、Step 4 のフル `proteus_stdlib.o` 単体検証は維持）

### 確認のみ・無変更方針（後方互換維持）

- [`src/driver/entries/stdlib_entry.scm`](../../../../src/driver/entries/stdlib_entry.scm), [`src/driver/entries/stdlib_gc_entry.scm`](../../../../src/driver/entries/stdlib_gc_entry.scm), [`src/driver/driver.scm`](../../../../src/driver/driver.scm), [`src/frontends/scheme/010_library.scm`](../../../../src/frontends/scheme/010_library.scm), [`tests/compiler/test_in_memory_pipeline.sh`](../../../../tests/compiler/test_in_memory_pipeline.sh) はフル `proteus_stdlib*.o` 後方互換を維持する（一般 AOT ユーザーコード側の細分化は [Issue #1150](../../1150-add-per-library-ubc-ucng-cache-and-aot-split-object-linking.md) / [Issue #1183](../../1183-enable-per-function-text-sections-and-gc-sections-tree-shaking.md) で実施）。

---

## 5. 実装方針 / Implementation Plan

Target Branch: `feat/1182-split-proteus-std-libs-into-minimal-kernel-and-extra-layers`

1. [x] **Step 1: `eval_in_language.scm` 1 行脱結合**
2. [x] **Step 2: 2 層ソース定義 ＆ カーネルエントリ新設**
3. [x] **Step 3: ビルドターゲット追加 ＆ コンパイラ／ツールリンク切替**
4. [x] **Step 4: 3-Stage Bootstrap ＆ スクリプト切替**（および `compiler_entry.scm` の既存ドリフト同期）
5. [x] **Step 5: 静的境界検証ゲート (`make verify_compiler_kernel_boundary`) 追加**
6. [x] **Step 6: 定量効果計測**
7. [x] **Step 7: 回帰検証 ＆ クローズ**

---

## 6. 完了条件 / Success Criteria (DoD)

- [x] [`src/core/eval_in_language.scm`](../../../../src/core/eval_in_language.scm#L4854) の `eval.scm` 結合が解消され、コンパイラ本体から Layer 1 へのシンボル参照が 0 件であること。
- [x] `PROTEUS_KERNEL_LIBS`（16 ファイル）から `build/proteus_kernel_stdlib.o` および `build/proteus_kernel_stdlib_gc.o` が生成され、`proteus-boot` / `proteus-modular` / `proteus-fast` / `proteus-cc` / 3-stage bootstrap / `build/lint_sexpr` がすべて kernel stdlib のみでビルド・動作すること。
- [x] `make verify_compiler_kernel_boundary` が PASS し、`build/proteus_kernel_stdlib.o` および `build/proteus_kernel_stdlib_gc.o` に Layer 1 シンボルが一切含まれないことが自動保証されること。
- [x] 変更前後の `.o` サイズ・`.text` サイズ・バイナリサイズ・単一ステージ stdlib コンパイル＆アセンブル時間の削減量が実測記録されていること。
- [x] 以下の品質ゲートを検証し PASS すること：
  - `make verify_zero_gauche`, `make lint_sexpr`, `make test_lint_sexpr`, `make test_r7rs_traceability`
  - `make check_scheme_no_diff`（0 差分）
  - `./bootstrap.sh`（3-stage `stage2 == stage3` ビット完全一致）＆ `make test_pure_bootstrap`（16/16）
  - `make -j4 jit cng vm proteus-cc`
  - `make test_fast`, `make test_verify_regression`（73/73）
  - `make test_split_link`, `make test_onestep_compile`（11/11）, `make test_builtin_ld`（9/9）, `make test_bootstrap_diagnostics`
  - `make test_r7rs_aot`（923/923）＆ `make test_r7rs_jit_cng`（`923/923×4`）
  - `bash .githooks/pre-commit`

---

## 7. 実施結果・定量計測サマリー / Results & Verification

### 定量削減効果（BEFORE / AFTER）

| 指標 | BEFORE（フル `proteus_stdlib`） | AFTER（最小 `proteus_kernel_stdlib`） | 差分 |
| --- | ---: | ---: | ---: |
| 対象ファイル数 / 行数 | 34 ファイル / 17,988 行 | 16 ファイル / 9,461 行 | **-18 ファイル / -8,527 行 (-47.4%)** |
| `proteus_*stdlib.o` ファイルサイズ | 2,137,656 B | 1,131,856 B | **-1,005,800 B (-47.1%)** |
| `proteus_*stdlib.o` `.text` サイズ | 1,304,117 B | 686,173 B | **-617,944 B (-47.4%)** |
| `proteus_*stdlib.o` `.data` サイズ | 67,120 B | 38,104 B | **-29,016 B (-43.2%)** |
| `proteus_*stdlib_gc.o` ファイルサイズ | 3,927,480 B | 1,917,480 B | **-2,010,000 B (-51.2%)** |
| `proteus_*stdlib_gc.o` `.text` サイズ | 2,056,359 B | 1,030,431 B | **-1,025,928 B (-49.9%)** |
| `bin/proteus-boot` / `bin/proteus-modular` | 11,382,376 B | 10,734,432 B | **-647,944 B (-5.7%)** |
| `bin/proteus-cc` | 13,520,928 B | 13,173,144 B | **-347,784 B (-2.6%)** |
| `build/lint_sexpr` | 2,475,656 B | 1,347,024 B | **-1,128,632 B (-45.6%)** |
| 単一ステージ stdlib コンパイル時間 | 9.35 s | 4.47 s | **-4.88 s (2.09×)** |
| 単一ステージ stdlib アセンブル時間 | 3.32 s | 1.47 s | **-1.85 s (2.26×)** |
| 単一ステージ stdlib 合計時間 | **12.67 s** | **5.94 s** | **-6.73 s (-53.1% / 2.13×)** |

### 品質ゲート検証結果

- **3-Stage Modular Bootstrap (`./bootstrap.sh`)**: PASS（`stage2-modular == stage3-modular` SHA-256: `5764888077bf9cd9b03a641bd7f0be1c274b02d6fe7ee3efc9fb78d2e471bafe`、`proteus_kernel_stdlib.s`: `3617a3cdeb80d82423a39cdc6cfc2bacdc4213a6cc3e193f3e1fdc2741ea1fbb`、`.o`: `ce4c3c650296d80db525d8c9839b4c79c6c26f7cecd7958e3b713f948fade264`、変更があったコンパイラモジュールは `compiler_base_runtime` のみ）
- **`make test_pure_bootstrap`**: 16 / 16 PASS（外部ツール完全隔離下での 3-stage pure bootstrap 完全固定点一致）
- **`make verify_compiler_kernel_boundary`**: PASS（Layer 1 代表 16 シンボル・`fn`/`gvar` 計 32 エントリが `build/proteus_stdlib.o` で全検出されることを事前確認済み、`proteus_kernel_stdlib{,_gc}.o` では 0 件）
- **`make verify_zero_gauche` / `make lint_sexpr` (514 ファイル) / `make test_lint_sexpr` (27/27) / `make test_r7rs_traceability` (168 `.sld` + 66 `.scm`)**: PASS
- **`make check_scheme_no_diff`**: PASS（0 差分）
- **`make test_split_link` / `make test_onestep_compile` (11/11) / `make test_builtin_ld` (9/9)**: PASS（初期コミット `7c97d3f` 以来未更新だった [`src/driver/entries/compiler_entry.scm`](../../../../src/driver/entries/compiler_entry.scm) の欠落 31 ファイルを `$(PASSES)` 全 99 ファイルと完全同期して解消）
- **`make test_bootstrap_diagnostics` / `make test_fast` / `make test_verify_regression` (73/73)**: PASS
- **`make test_r7rs_aot` (923/923) / `make test_r7rs_jit_cng` (923/923×4)**: PASS
- **備考（`test_incremental` 既知閾値）**: [`tests/compiler/test_incremental_build.sh`](../../../../tests/compiler/test_incremental_build.sh) は未変更のまま実行し、LIR（`4,745 ms` < 10,000 ms）・Frontend（`3,958 ms` < 10,000 ms）・増分ビルド後実行（`fib 10 = 55`）はすべて PASS。本 Issue で未変更の `backend_x86_peephole`（2.0 MB `.o`）のみ `12,153 ms` と 10,000 ms の既存閾値を超過したため、閾値は緩和せず記録にとどめた。
