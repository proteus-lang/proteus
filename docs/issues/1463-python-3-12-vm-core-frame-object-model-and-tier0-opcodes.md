---
ID: 1463
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Python 3.12 バイトコード VM コア（<py-frame>・最小オブジェクトモデル・組み込み型・Tier 0 約 40 命令）（Phase VM-1） (ID: 1463)

## 1. 概要 / Summary
[Issue #1462](1462-python-3-12-pyc-marshal-v4-loader-code-obj-and-bytecode-verifier.md) でロード・検証した `<py-code>` を実際に実行する **Python 3.12 専用バイトコード VM コア（Phase VM-1）** を実装する。

対象範囲（サブシステム S3・S4 Tier 0・S5 最小層）:
1. **第一級ヒープフレーム `<py-frame>` ＆ コールスタック**: `f_code`, `f_lasti`, `f_localsplus`（`nlocals + ncells + nfree` 単一ベクタ、$O(1)$ インデックス参照）, `f_stack`/`f_sp`, `f_globals`, `f_builtins`, `f_back`, `f_exc_info`, `f_state`（`'created` | `'executing` | `'suspended` | `'completed`）。Fuel 上限と最大再帰深度（既定 `1000`、CWE-400/674）を強制する。
2. **統一オブジェクトモデル `<py-obj>`（Proteus 既存資産再利用）**: `int`（61-bit fixnum + `lib/core/bignum.scm`）, `float`（`lib/core/ieee754.scm`）, `bool`, `None`, `str`（UTF-8）, `bytes`（`bytevector`）, `tuple`, `list`, `dict`（Python 3.7+ 挿入順保持）, `set`/`frozenset`, `slice`, `range`, `function`, および最小 `builtins`（`object`, `type`, `bool`, `int`, `float`, `str`, `bytes`, `list`, `tuple`, `dict`, `set`, `frozenset`, `slice`, `range`, `len`, `iter`, `next`, `print`, `repr`, `abs`, `min`, `max`, `sum`, `enumerate`, `zip`, `map`, `filter`, `id`, `hash`, `ord`, `chr`）。
3. **Tier 0 命令セット（約 40 基本命令）**:
   - 制御・スタック: `RESUME`, `CACHE`, `NOP`, `POP_TOP`, `PUSH_NULL`, `COPY`, `SWAP`, `EXTENDED_ARG`, `JUMP_FORWARD`, `JUMP_BACKWARD`, `JUMP_BACKWARD_NO_INTERRUPT`, `POP_JUMP_IF_FALSE`, `POP_JUMP_IF_TRUE`, `POP_JUMP_IF_NONE`, `POP_JUMP_IF_NOT_NONE`, `RETURN_VALUE`, `RETURN_CONST`
   - 変数・定数: `LOAD_CONST`, `LOAD_FAST`, `LOAD_FAST_CHECK`, `LOAD_FAST_AND_CLEAR`, `STORE_FAST`, `DELETE_FAST`, `LOAD_GLOBAL`, `STORE_GLOBAL`, `LOAD_NAME`, `STORE_NAME`
   - 演算・比較: `UNARY_NEGATIVE`, `UNARY_NOT`, `UNARY_INVERT`, `BINARY_OP`, `COMPARE_OP`, `IS_OP`, `CONTAINS_OP`
   - 関数・コンテナ・反復: `CALL`, `KW_NAMES`, `MAKE_FUNCTION`, `BUILD_TUPLE`, `BUILD_LIST`, `BUILD_SET`, `BUILD_MAP`, `BUILD_CONST_KEY_MAP`, `BUILD_STRING`, `BINARY_SUBSCR`, `STORE_SUBSCR`, `BINARY_SLICE`, `STORE_SLICE`, `GET_ITER`, `FOR_ITER`, `END_FOR`

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-11 多言語フロントエンド設計書](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-22 言語ワークベンチ ＆ Direct Cogen 設計書](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [DSN-33-23 バイトコード VM・Tiered JIT ＆ メタトレーシング JIT 設計書](../designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)
- 前提 Issue:
  - [Issue #1462 (Phase VM-0: `.pyc` / `marshal` v4 ローダ・`<py-code>`・検証器)](1462-python-3-12-pyc-marshal-v4-loader-code-obj-and-bytecode-verifier.md)
- 後続 Issue:
  - [Issue #1464 (Phase VM-2: Tier 1 クロージャ・OOP・例外・with・import・Intrinsics)](1464-python-3-12-vm-tier1-closures-oop-exceptions-with-import-and-intrinsics.md)
  - [Issue #1466 (Phase VM-4: Meta-Tracing JIT・インラインキャッシュ・Direct Cogen 統合)](1466-python-3-12-vm-meta-tracing-jit-inline-cache-and-direct-cogen.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/frontends/python/vm/frame.scm`（新規: `<py-frame>` ＆ コールスタック）
- [ ] `src/frontends/python/runtime/objects.scm`（新規: `<py-obj>`・基本型・挿入順保持 `dict`/`set`）
- [ ] `src/frontends/python/runtime/builtins.scm`（新規: 最小 `builtins` 辞書）
- [ ] `src/frontends/python/vm/eval.scm`（新規: Tier 0 バイトコードディスパッチループ）
- [ ] [mk/sources.mk](../../mk/sources.mk) / [mk/test_compiler.mk](../../mk/test_compiler.mk) / [Makefile](../../Makefile)（`test_python_vm_tier0`・`lint_sexpr` 配線）
- [ ] `tests/python/test_py312_vm_tier0.scm`（新規）
- [ ] `tests/python/test_py312_vm_tier0_diff.sh`（新規: CPython 3.12.3 `.pyc` 差分実行オラクル）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1463-python-3-12-vm-core-frame-and-tier0`

> （`polish-issue` フェーズで値表現・`BINARY_OP` 全 13×2 種コード表・`COMPARE_OP` 引数規約を確定予定）

1. `<py-frame>`（`f_lasti` / `f_localsplus` / `f_stack` / `f_sp` / `f_state`）および Fuel・再帰深度ガード（CWE-400/674）を実装する。
2. `<py-obj>` と基本型（`bignum`/`ieee754`/挿入順保持 `dict`/`set` 再利用）および最小 `builtins` を実装する。
3. Tier 0 約 40 命令のディスパッチループを実装し、CPython 3.12.3 がコンパイルした `.pyc` をそのまま実行する。
4. `PASSES_LIB` / `WASM_*_SRCS` から完全隔離し（`+0 B` / `0 diff`）、Zero-Gauche VM 上で差分オラクルを検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] CPython 3.12.3 が生成した算術・`bignum`・再帰（`fib`/`fact`）・ループ・リスト/タプル/辞書/集合/スライス操作・PEP 709 内包表記の `.pyc` を実行し、標準出力・戻り値が CPython 3.12.3 と 100% 一致すること
- [ ] Fuel 超過・最大再帰深度超過・未定義変数（`UnboundLocalError`/`NameError` 相当）が Fail-Closed 停止すること
- [ ] `lint_sexpr` / `verify_zero_gauche` / `verify_module_headers` / `check_scheme_no_diff`（0 diff）および `test_python_vm_tier0` が PASS すること
