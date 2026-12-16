---
ID: 1134
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-17
---

# [FEAT/ENH] Direct Cogen (proteus-cogen) のスタブ・gosh 依存撤廃と実動作スタンドアロン AOT コンパイラ導出 ＆ (proteus workbench) 標準ライブラリ整備 (ID: 1134)

## 1. 概要 / Summary
現在 [`src/workbench/cogen.scm`](../../../src/workbench/cogen.scm#L366-L458) の `synthesize-compiler-cli-source` および `run-cogen-cli` は、入力インタプリタ定義（`interp-text`）を解釈しないスタブ出力であり、`#!/usr/bin/env gosh`（Gauche 依存）を書き出す実装に留まっている。本 Issue ではスタブおよび `gosh` 依存を完全に撤廃し、PEG 文法＋ステージ多相評価器（`Now`/`Later` 辞書）から Tower Collapse 経由で実際にゲスト言語を LIR・ネイティブ ELF / C99 へコンパイルするスタンドアロン AOT コンパイラバイナリの導出と、標準ライブラリ `(proteus workbench)` および Dual Source Span 診断統合を実装する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-25 §2 (Direct Cogen × ステージ多相の実体化)](../../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md#2-柱-1-direct-cogen--ステージ多相の実体化dsn-33-22-ギャップ解消)
  - [DSN-33-22 §4 / §8.3 (言語ワークベンチ・Direct Cogen 設計書)](../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [DSN-33-21 (ステージ多相メタコンパイラ ＆ 二村射影)](../../designs/DSN-33-21-proteus_stage_polymorphic_metacompiler_and_futamura_projection_architecture.md)
  - [REQ-01 (REQ-FR-05)](../../requirements/REQ-01-system_requirements.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [cogen.scm](../../../src/workbench/cogen.scm) (`synthesize-compiler-cli-source`, `run-cogen-cli`, `cogen-driver-prepare!`, PEG/評価器抽出、Tower Collapse ＆ `--target=elf/c/scheme/eval` 実合成)
- [x] [proteus-cogen](../../../bin/proteus-cogen) (`#!/usr/bin/env gosh` 廃止、Zero-Gauche POSIX ラッパ化)
- [x] [driver.scm](../../../src/driver/driver.scm) (`--cogen` CLI オプション拡充 `--output`, `--opt-level`, `--emit-scheme-only`, `-h`/`--help` ＆ インメモリ Cogen ELF コンパイル統合)
- [x] [diagnostic.scm](../../../src/core/diagnostic.scm) (`--diag-format=sexpr` への `(dual-span ...)` 構造化出力統合)
- [x] [stage_impl.scm](../../../lib/proteus/workbench/stage_impl.scm), [stage.sld](../../../lib/proteus/workbench/stage.sld), [frame_impl.scm](../../../lib/proteus/workbench/frame_impl.scm), [frame.sld](../../../lib/proteus/workbench/frame.sld), [workbench_impl.scm](../../../lib/proteus/workbench/workbench_impl.scm), [workbench.sld](../../../lib/proteus/workbench.sld) (新規作成)
- [x] [proteus_workbench_libs.scm](../../../src/driver/proteus_workbench_libs.scm) (新規作成：インタプリタ/CNG 用ライブラリ登録)
- [x] [compile_and_go.scm](../../../src/driver/compile_and_go.scm), [jit.scm](../../../src/driver/jit.scm), [sources.mk](../../../mk/sources.mk), [build.mk](../../../mk/build.mk)
- [x] [test_workbench_cogen.scm](../../../tests/workbench/test_workbench_cogen.scm), [test_proteus_workbench_libs.scm](../../../tests/workbench/test_proteus_workbench_libs.scm) (新規作成), [test_compiler.mk](../../../mk/test_compiler.mk)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1134-realize-zero-gauche-direct-cogen-and-workbench-library`

1. **Dual Source Span の S 式診断統合 (`src/core/diagnostic.scm`)**:
   - `*diagnostic-dual-span-table*` を追加し、`make-diagnostic` が `dual-source-span?` を受けた際に登録（従来の人間向け `"evaluator context: ..."` 注記は維持）。
   - `%build-diagnostic-sexpr` で `dual-span` 存在時のみ `(dual-span (interp-file ...) (interp-line ...) (interp-col ...))` を追加出力（既存診断の完全不変性を維持）。
2. **`bin/proteus-cogen` ＆ `src/driver/driver.scm` の Zero-Gauche 化**:
   - `bin/proteus-cogen` から `#!/usr/bin/env gosh` および Gauche モジュール読み込みを全廃し、`build/proteus-modular` / `bin/proteus-modular` / `bin/proteus-boot` を起動する純粋 POSIX `/bin/sh` ラッパ (`--cogen "$@"`) へ置換。
   - `src/driver/driver.scm` に `--output <path>`, `--opt-level <lvl>`, `--emit-scheme-only`, `--cogen -h/--help` を追加。
3. **`src/workbench/cogen.scm` のスタブ撤廃 ＆ 実 AOT コンパイラ合成**:
   - `%cogen-extract-peg-rules` / `%cogen-extract-interp-rules` により文法・評価器定義を解析・検証（CWE-400 深度・件数上限、CWE-78/22 パス検証）。
   - `synthesize-compiler-cli-source`（3 引数互換 ＆ 6 引数拡張）から `gosh` シバンを撤廃し、S 式＋インフィックス DSL パーサ（行・列スパン追跡）、Dual Source Span 診断（human / sexpr）、Tower Collapse エンジン（Now 定数畳み込み＋Later 静的フレームスロット）、およびマルチターゲット出力（`--target=elf` / `c` / `scheme` / `eval`）を備えた純粋 Proteus 適合コードを生成する。
   - `run-cogen-cli` は中間 `.cogen.scm` を出力し、`process-exec`（シェル非経由）でネイティブ Proteus コンパイラ `--target=elf` により実 ELF64 バイナリをコンパイル・出力する（`--emit-scheme-only` / `.scm` 指定時はソース直接出力）。
4. **`(proteus workbench)` 標準ライブラリ群の構築 ＆ 5 モード統合**:
   - `lib/proteus/workbench/{stage,frame}` およびファサード `(proteus workbench)` を作成（`Traceability: docs/ref_r7rs_compliance.md` ヘッダ必須）。
   - `src/driver/proteus_workbench_libs.scm`, `compile_and_go.scm`, `jit.scm`, `mk/sources.mk`, `mk/build.mk` へ配線し、4 インタプリタモード＋AOT `--target=elf` で共通利用可能にする。
5. **検証 ＆ 品質ゲート (`mk/test_compiler.mk`, `tests/workbench/`)**:
   - `verify_zero_gauche` の監査対象に `src/workbench/` と `bin/proteus-cogen` を追加。
   - `test_workbench_cogen` / `test_case_c_offline_futamura_cogen` で生成バイナリが実 ELF64 であること、ゲストプログラムを ELF/C99/Scheme へコンパイル・実行して期待値（`42`, `30` 等）を返すこと、構文エラー時に `(dual-span ...)` 診断が出力されることを検証する。
   - 新規 `test_proteus_workbench_libs` で全 5 実行モード E2E を検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `src/workbench/cogen.scm` および `bin/proteus-cogen` からスタブ出力と `#!/usr/bin/env gosh` / Gauche 依存を完全排除（`verify_zero_gauche` に `src/workbench/`・`bin/proteus-cogen` 監査を含め PASS）。
- [x] `proteus-cogen` / `proteus --cogen` で生成したコンパイラが実 ELF64 バイナリであり、ゲストソースから `--target=elf` / `--target=c` / `--target=scheme` / `--target=eval` で期待結果（`42`, `30` 等）を出力すること。
- [x] `src/core/diagnostic.scm` の `--diag-format=sexpr` および Cogen 生成コンパイラが `(dual-span ...)` 構造化診断を出力し、非 Dual 診断への差分がゼロであること。
- [x] `(proteus workbench)` / `(proteus workbench stage)` / `(proteus workbench frame)` が全 5 実行モード（`proteus --mode=tiered/trace/eval`, `proteus-cng`, `proteus-vm`, AOT `--target=elf`）で動作し `test_proteus_workbench_libs` が PASS すること。
- [x] 全品質ゲート PASS: `verify_zero_gauche` PASS、`lint_sexpr` 417 ファイル PASS、`test_lint_sexpr` 23/23 PASS、`test_r7rs_traceability` 124 `.sld` / 56 `.scm` 100% PASS、`check_scheme_no_diff` 0 差分、`./bootstrap.sh` `stage2 == stage3` ビット完全一致 (SHA-256: `928514bbd37a6fbe5f125600a1b4a809fc0886d014c15a5ac2eb3b25c2f50d4f`)、`make -j4 jit cng vm`、`test_workbench_cogen`（全 6 グループ＋ELF64/C99/Scheme/Eval＋`(dual-span)`）PASS、`test_case_c_offline_futamura_cogen` 37/37＋`scheme_s_expr.peg` 自己再生成 ELF64 PASS、`test_proteus_workbench_libs` 4 モード＋AOT ELF PASS、`test_r7rs_jit_cng` 923/923×4 PASS、`make -j4 test_fast` PASS。
