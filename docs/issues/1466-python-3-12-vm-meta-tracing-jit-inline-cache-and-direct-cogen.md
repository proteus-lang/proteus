---
ID: 1466
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Python 3.12 VM × Proteus Meta-Tracing JIT（jit-merge-point/仮想化/Deopt）・PEP 659 CACHE インラインキャッシュ ＆ Direct Cogen 統合（Phase VM-4） (ID: 1466)

## 1. 概要 / Summary
Proteus 上で Python 専用バイトコード VM を構築する最大の強みである **Meta-Tracing JIT（[DSN-33-23](../designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)）**・**Direct Cogen（[DSN-33-22](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)）**・**PEP 659 インラインキャッシュ** を Python 3.12 VM に統合する（サブシステム S6 / Phase VM-4）。

対象範囲:
1. **PEP 659 簡易インラインキャッシュ（`CACHE` スロット活用）**: `LOAD_GLOBAL`（4 語）・`LOAD_ATTR`（9 語）・`STORE_ATTR`（4 語）・`CALL`（3 語）・`BINARY_OP`（1 語）の `CACHE` 領域にバージョンタグ付きエントリを保持し、未 JIT 期間・非ループ関数を高速化する。
2. **Proteus Meta-Tracing JIT 統合（`case_b_eval.scm` パターン）**:
   - Green 変数 = `(co_code, pc)`、Red 変数 = `(f_localsplus, f_stack, f_sp)`。
   - `JUMP_BACKWARD` / `JUMP_BACKWARD_NO_INTERRUPT` / `FOR_ITER` バックエッジに `jit-merge-point` を配置し、`IDLE → RECORDING → COMPILED` 自動遷移。
   - `%jit-guard-type-runtime` による型投機（例: `int × int`）と Virtual Allocation（逃避解析縮退）でボックス化・ディスパッチを消去 → `trace->lir-program` → W^X ネイティブ実行。
   - 型変化・61-bit 溢れ（`bignum` 化）時の `<deopt-snapshot>` 無損失 Bailout（`(f_lasti, f_localsplus, f_stack, f_sp)` 復元）。
3. **Direct Cogen（第 1・第 2 二村射影）統合**: `<py-code>` を `Now`、`<py-frame>` を `Later` とするステージ多相 VM 評価器を用意し、`.pyc` → 静的 AOT バイナリ（x86-64 ELF / AArch64 / C / Wasm32）および `.pyc` コンパイラ `py312c` を自動導出する。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-22 言語ワークベンチ ＆ Direct Cogen 設計書](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [DSN-33-23 バイトコード VM・Tiered JIT ＆ メタトレーシング JIT 設計書](../designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)
  - [DSN-33-41 継続的性能評価・ベンチマーク設計書](../designs/DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)
- 参照既存実装:
  - [`src/jit/case_b_eval.scm`](../../src/jit/case_b_eval.scm)
  - [`src/workbench/cogen.scm`](../../src/workbench/cogen.scm)
- 前提 Issue:
  - [Issue #1463 (Phase VM-1: Tier 0 VM)](1463-python-3-12-vm-core-frame-object-model-and-tier0-opcodes.md)
  - [Issue #1464 (Phase VM-2: Tier 1 VM)](1464-python-3-12-vm-tier1-closures-oop-exceptions-with-import-and-intrinsics.md)
  - [Issue #1465 (Phase VM-3: Tier 2 VM)](1465-python-3-12-vm-tier2-generators-pattern-matching-async-and-monitoring.md)
- 後続 Issue:
  - [Issue #1468 (Phase VM-5: バイトコードコンパイラ・`proteus-py` 統合)](1468-python-3-12-bytecode-compiler-pyc-serializer-and-proteus-py-driver.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/frontends/python/vm/inline_cache.scm`（新規: `CACHE` スロット管理 ＆ 型/グローバル版数無効化）
- [ ] `src/frontends/python/vm/jit_bridge.scm`（新規: `jit-merge-point` / Green-Red 分離 / 仮想化 / `<deopt-snapshot>`）
- [ ] `src/frontends/python/vm/stage_poly_vm.scm`（新規: Direct Cogen 用ステージ多相 VM 評価器）
- [ ] `src/frontends/python/vm/eval.scm`（拡張: IC ＆ JIT フック配線）
- [ ] [mk/sources.mk](../../mk/sources.mk) / [mk/test_compiler.mk](../../mk/test_compiler.mk) / [Makefile](../../Makefile)（`test_python_vm_jit_cogen`・`lint_sexpr` 配線）
- [ ] `tests/python/test_py312_vm_jit_cogen.scm` / `tests/python/test_py312_vm_jit_bench.sh`（新規）
- [ ] [docs/designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md](../designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)（Python 3.12 バイトコード VM の Green/Red 分離・`jit-merge-point`・無損失 `<deopt-snapshot>`→`f_lasti` 復帰契約・PEP 659 `CACHE` 協調を追記）
- [ ] [docs/designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)（`<py-code>`=`Now` / `<py-frame>`=`Later` ステージ多相 VM ＆ `py312c` 導出を追記）
- [ ] [docs/designs/DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md](../designs/DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)（Python 3.12 VM vs Meta-Tracing JIT vs CPython 3.12.3 ベンチマーク指標を追記）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1466-python-3-12-vm-meta-tracing-jit-and-cogen`

> （`polish-issue` フェーズでトレース長上限・W^X 保護・Deopt ループ黒リスト条件・Direct Cogen 対象命令範囲を確定予定）

1. `CACHE` スロットへの版数タグ付きインラインキャッシュ（`LOAD_GLOBAL`/`LOAD_ATTR`/`STORE_ATTR`/`CALL`/`BINARY_OP`）と無効化機構を実装する。
2. `src/jit/case_b_eval.scm` と同パターンで `jit-merge-point`・型ガード・仮想化・`trace->lir-program`・無損失 Deopt を接続する。
3. `<py-code>`=`Now` / `<py-frame>`=`Later` のステージ多相 VM で第 1・第 2 二村射影（`.pyc` → 静的 ELF/Wasm、`py312c`）を実証する。
4. **三重差分オラクル（VM 実行 vs Meta-Tracing JIT 実行 vs CPython 3.12.3）** とホットループ高速化ベンチマークを整備する。
5. 実装時に [DSN-33-23](../designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)・[DSN-33-22](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)・[DSN-33-41](../designs/DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md) を本実装仕様および実測値と同期する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] ホットループで `IDLE → RECORDING → COMPILED` トレースコンパイルと型ガード仮想化縮退が発火し、インタプリタ実行に対する有意な高速化を実測記録していること
- [ ] ループ途中での型変化（`int → float`）および `bignum` オーバーフローで `<deopt-snapshot>` が無損失に VM へ復帰し、VM / JIT / CPython 3.12.3 の 3 者結果が 100% 一致すること
- [ ] Direct Cogen 第 1 二村射影で代表的な `.pyc` がネイティブ ELF 化され、VM 実行と一致すること
- [ ] `lint_sexpr` / `verify_zero_gauche` / `verify_module_headers` / `check_scheme_no_diff`（0 diff）および `test_python_vm_jit_cogen` が PASS すること
- [ ] [DSN-33-23](../designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)・[DSN-33-22](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)・[DSN-33-41](../designs/DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md) が更新されていること
