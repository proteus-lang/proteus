---
ID: 1468
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Python 3.12 バイトコードコンパイラ（L_py_ast + scope_legb → <py-code> / .pyc）・compile/eval/exec ＆ proteus-py / --frontend=python 統合（Phase VM-5） (ID: 1468)

## 1. 概要 / Summary
[Issue #1467](1467-python-3-12-full-peg-grammar-token-emitter-and-ast-diff-oracle.md)（完全パーサ）と [Issue #1462](1462-python-3-12-pyc-marshal-v4-loader-code-obj-and-bytecode-verifier.md)〜[Issue #1466](1466-python-3-12-vm-meta-tracing-jit-inline-cache-and-direct-cogen.md)（Python 3.12 VM ＆ JIT/Cogen）を接続し、**ホスト CPython 非依存の完全自前 `.py → .pyc → VM/JIT/Cogen` パイプライン（サブシステム S7 / Phase VM-5）** を完成させる。

対象範囲:
1. **Python 3.12 バイトコードコンパイラ（`src/frontends/python/compiler/`）**:
   - `L_py_ast` + `<py-scope>`（[`scope_legb.scm`](../../src/frontends/python/scope_legb.scm)）→ 基本ブロック CFG（論理命令列＋シンボリックラベル＋例外リージョン表）。
   - PEP 709 内包表記インライン化、全 119 基本命令の生成。
   - 簡易ピープホール最適化（定数畳み込み・到達不能ブロック除去・`RETURN_CONST` 化）。
   - `EXTENDED_ARG` 挿入を伴うジャンプオフセット不動点計算、静的 `co_stacksize` 算出、`CACHE` パディング挿入、`co_exceptiontable` / `co_linetable` エンコード。
2. **`marshal` v4 シリアライザ ＆ `.pyc` エミッタ（PEP 552）**: 自前 `<py-code>` を CPython 3.12.3 互換 `.pyc` へ書き出す。
3. **組み込み `compile()` / `eval()` / `exec()` 実装**: ランタイムから自前パーサ＋バイトコードコンパイラを呼び出す完全セルフホスト実行。
4. **統合ドライバ ＆ CLI（`--frontend=python` / `proteus-py`）**: `.py` ソース・`.pyc` バイナリの双方を統一ドライバから実行（VM / JIT / Direct Cogen 切替）。
5. **設計書同期**: [DSN-33-11](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md) §4.5 を VM-0〜VM-5 ロードマップ構成へ更新。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-11 多言語フロントエンド設計書（§4.5）](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md#45-python-312-フロントエンド--専用バイトコード-vm-アーキテクチャphase-py0vm-0vm-5py1)
  - [DSN-33-22 言語ワークベンチ ＆ Direct Cogen 設計書](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [DSN-33-23 バイトコード VM・Tiered JIT ＆ メタトレーシング JIT 設計書](../designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)
- 前提 Issue:
  - [Issue #1462 (Phase VM-0)](1462-python-3-12-pyc-marshal-v4-loader-code-obj-and-bytecode-verifier.md)
  - [Issue #1463 (Phase VM-1)](1463-python-3-12-vm-core-frame-object-model-and-tier0-opcodes.md)
  - [Issue #1464 (Phase VM-2)](1464-python-3-12-vm-tier1-closures-oop-exceptions-with-import-and-intrinsics.md)
  - [Issue #1465 (Phase VM-3)](1465-python-3-12-vm-tier2-generators-pattern-matching-async-and-monitoring.md)
  - [Issue #1466 (Phase VM-4)](1466-python-3-12-vm-meta-tracing-jit-inline-cache-and-direct-cogen.md)
  - [Issue #1467 (Phase Py1)](1467-python-3-12-full-peg-grammar-token-emitter-and-ast-diff-oracle.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/frontends/python/compiler/cfg_compile.scm`（新規: `L_py_ast` + `<py-scope>` → CFG / 論理命令列）
- [ ] `src/frontends/python/compiler/peephole.scm`（新規: 定数畳み込み・DCE・`RETURN_CONST`）
- [ ] `src/frontends/python/compiler/assemble.scm`（新規: `EXTENDED_ARG` 不動点・`co_stacksize`・`CACHE`・`co_exceptiontable`/`co_linetable`）
- [ ] `src/frontends/python/vm/pyc_marshal.scm`（拡張: `marshal` v4 シリアライザ ＆ `.pyc` 出力）
- [ ] `src/frontends/python/runtime/builtins.scm`（拡張: `compile()` / `eval()` / `exec()`）
- [ ] `src/driver/py_driver.scm`（新規: `proteus-py` / `--frontend=python` ドライバ）
- [ ] [docs/designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)（§4.5 VM-0〜VM-5 完了ステータス同期）
- [ ] [docs/designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md](../designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)（`proteus-py` / `--frontend=python` 完動昇格）
- [ ] [docs/processes/MNG-01-document_ledger.md](../processes/MNG-01-document_ledger.md) / [docs/requirements/REQ-02-feature_list.md](../requirements/REQ-02-feature_list.md)（第 3 フロントエンド Python 3.12 ＆ `proteus-py` を正式登録）
- [ ] [mk/sources.mk](../../mk/sources.mk) / [mk/test_compiler.mk](../../mk/test_compiler.mk) / [Makefile](../../Makefile)（`proteus-py`・`test_python_vm_e2e` 配線）
- [ ] `tests/python/test_py312_compiler_and_interop.sh`（新規: 双方向 `.pyc` 相互運用・三重オラクル）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1468-python-3-12-bytecode-compiler-and-proteus-py`

> （`polish-issue` フェーズで CFG 最適化範囲・`.pyc` 出力パス CWE-22 ガード・CLI オプション規約を確定予定）

1. `L_py_ast` + `<py-scope>` から全 119 基本命令 CFG を生成し、ピープホール・`EXTENDED_ARG` 不動点・`co_stacksize`・`CACHE` パディング・テーブルエンコードを実装する。
2. `marshal` v4 シリアライザと `.pyc` 出力（PEP 552、CWE-22 出力パス検証付き）を実装する。
3. `compile()` / `eval()` / `exec()` および `proteus-py` / `--frontend=python` を配線し、VM / JIT / Direct Cogen 実行モードを統合する。
4. ホスト Python 3.12.3 との **双方向 `.pyc` 相互運用テスト**（Proteus 生成 `.pyc` を CPython が実行 ＆ CPython 生成 `.pyc` を Proteus が実行）と三重オラクルを整備する。
5. 実装完了時に [DSN-33-11](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md) §4.5 の完了ステータスを同期し、[DSN-33](../designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)・[MNG-01](../processes/MNG-01-document_ledger.md)・[REQ-02](../requirements/REQ-02-feature_list.md) へ第 3 フロントエンド Python 3.12 ＆ `proteus-py` を正式登録する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] Proteus コンパイラが生成した `.pyc` をホスト Python 3.12.3 が無エラーでロード・実行でき、逆にホスト生成 `.pyc` の実行結果とも 100% 一致すること
- [ ] `compile()` / `eval()` / `exec()` および `proteus-py`（`.py` / `.pyc` 両対応）がゼロ Gauche で動作すること
- [ ] [DSN-33-11](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md) §4.5 が VM-0〜VM-5 完了状態へ同期され、[DSN-33](../designs/DSN-33-proteus_underlying_x86_native_aot_compiler_architecture_specification.md)・[MNG-01](../processes/MNG-01-document_ledger.md)・[REQ-02](../requirements/REQ-02-feature_list.md) が更新されていること
- [ ] `lint_sexpr` / `verify_zero_gauche` / `verify_module_headers` / `check_scheme_no_diff`（0 diff）および `test_python_vm_e2e` が PASS すること
