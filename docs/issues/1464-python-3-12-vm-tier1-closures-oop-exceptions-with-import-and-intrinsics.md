---
ID: 1464
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Python 3.12 VM Tier 1（クロージャ・クラス/C3 MRO/ディスクリプタ・例外/except*・with・import・PEP 701/695 Intrinsics）（Phase VM-2） (ID: 1464)

## 1. 概要 / Summary
[Issue #1463](1463-python-3-12-vm-core-frame-object-model-and-tier0-opcodes.md) の Tier 0 VM 上に、Python 3.12 の実用言語意味論（クロージャ・OOP・例外・コンテキストマネージャ・モジュールインポート・f-string・PEP 695/654 Intrinsics）を実行する **Tier 1（約 45 命令）** および完全オブジェクトプロトコルを実装する（サブシステム S4 Tier 1・S5 拡張層）。

対象範囲:
1. **クロージャ（`cell`/`free`）**: `MAKE_CELL`, `LOAD_CLOSURE`, `LOAD_DEREF`, `STORE_DEREF`, `DELETE_DEREF`, `COPY_FREE_VARS`, `LOAD_FROM_DICT_OR_GLOBALS`, `LOAD_FROM_DICT_OR_DEREF`。
2. **OOP・メタモデル・属性プロトコル**: `type`/`object` 階層、C3 線形化 MRO、データ／非データディスクリプタ（`__get__`/`__set__`/`__delete__`）、bound method、ダンダー解決（reflected `__radd__` 等、比較、`__bool__`/`__len__`、`__iter__`/`__next__`、`__getitem__`/`__setitem__`、`__enter__`/`__exit__`、`__call__`）、命令（`LOAD_ATTR`, `STORE_ATTR`, `DELETE_ATTR`, `LOAD_SUPER_ATTR`, `LOAD_BUILD_CLASS`, `SETUP_ANNOTATIONS`, `LOAD_LOCALS`）、組み込み（`super`, `__build_class__`, `isinstance`, `issubclass`, `getattr`, `setattr`, `hasattr`）。
3. **例外階層 ＆ PEP 626 `co_exceptiontable` 二分探索ディスパッチ**: `BaseException` → `Exception` / `StopIteration` / `GeneratorExit` / `BaseExceptionGroup` / `ExceptionGroup`、命令（`PUSH_EXC_INFO`, `POP_EXCEPT`, `CHECK_EXC_MATCH`, `CHECK_EG_MATCH`, `RAISE_VARARGS`, `RERAISE`, `LOAD_ASSERTION_ERROR`）、トレースバック（`co_linetable` 連携）。
4. **`with` / `import` / アンパック / コレクション / PEP 701 f-string / Python 3.12 Intrinsics**: `BEFORE_WITH`, `WITH_EXCEPT_START`, `IMPORT_NAME`, `IMPORT_FROM`, `UNPACK_SEQUENCE`, `UNPACK_EX`, `CALL_FUNCTION_EX`, `CALL_INTRINSIC_1`（`INTRINSIC_TYPEVAR` 等）, `CALL_INTRINSIC_2`（`INTRINSIC_SET_TYPEPARAM_DEFAULT` / `INTRINSIC_PREP_RERAISE_STAR` 等）, `FORMAT_VALUE`, `LIST_APPEND`, `LIST_EXTEND`, `SET_ADD`, `SET_UPDATE`, `MAP_ADD`, `DICT_MERGE`, `DICT_UPDATE`, `DELETE_NAME`, `DELETE_GLOBAL`, `DELETE_SUBSCR`, `BUILD_SLICE`。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-11 多言語フロントエンド設計書](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-23 バイトコード VM・Tiered JIT ＆ メタトレーシング JIT 設計書](../designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)
- 前提 Issue:
  - [Issue #1463 (Phase VM-1: `<py-frame>`・最小オブジェクトモデル・Tier 0 命令)](1463-python-3-12-vm-core-frame-object-model-and-tier0-opcodes.md)
- 後続 Issue:
  - [Issue #1465 (Phase VM-3: Tier 2 ジェネレータ・PEP 634・async/await・PEP 669 監視互換)](1465-python-3-12-vm-tier2-generators-pattern-matching-async-and-monitoring.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/frontends/python/runtime/class_model.scm`（新規: `type`/`object`・C3 MRO・ディスクリプタ・ダンダー解決）
- [ ] `src/frontends/python/runtime/exceptions.scm`（新規: 例外階層・`ExceptionGroup`・`co_exceptiontable` 巻戻し）
- [ ] `src/frontends/python/runtime/intrinsics.scm`（新規: Python 3.12 `CALL_INTRINSIC_1`/`2` ID テーブル）
- [ ] `src/frontends/python/runtime/importlib_lite.scm`（新規: 安全パス検証付きモジュールインポート）
- [ ] `src/frontends/python/runtime/builtins.scm`（拡張: `super`, `__build_class__`, `isinstance` 等）
- [ ] `src/frontends/python/vm/eval.scm`（拡張: Tier 1 約 45 命令）
- [ ] [mk/sources.mk](../../mk/sources.mk) / [mk/test_compiler.mk](../../mk/test_compiler.mk) / [Makefile](../../Makefile)（`test_python_vm_tier1`・`lint_sexpr` 配線）
- [ ] `tests/python/test_py312_vm_tier1.scm` / `tests/python/test_py312_vm_tier1_diff.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1464-python-3-12-vm-tier1-oop-exceptions`

> （`polish-issue` フェーズで C3 MRO 競合・`except*` 分割意味論・`IMPORT_NAME` パス制限 CWE-22 ガードを確定予定）

1. クロージャ（`cell`/`free`）と `co_exceptiontable` 二分探索によるゼロコスト例外ディスパッチを実装する。
2. `type`/`object`・C3 MRO・ディスクリプタ・ダンダーメソッド・`super()`・`__build_class__` を実装する。
3. `with`・アンパック・`CALL_FUNCTION_EX`・PEP 701 `FORMAT_VALUE`・`CALL_INTRINSIC_1/2`（PEP 695/654）・`import`（CWE-22 パス検証付き）を実装する。
4. CPython 3.12.3 生成 `.pyc` に対する差分テスト群を追加・検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] クロージャ（`cell`/`free`）・多重継承／C3 MRO・ディスクリプタ・`super()`・`try`/`except`/`except*`/`finally`・`with`・PEP 701 f-string・PEP 695 型パラメータ構文・`import` の `.pyc` 実行結果が CPython 3.12.3 と 100% 一致すること
- [ ] `import` パス探索でパストラバーサル（CWE-22）や NUL バイトが Fail-Closed 拒否されること
- [ ] `lint_sexpr` / `verify_zero_gauche` / `verify_module_headers` / `check_scheme_no_diff`（0 diff）および `test_python_vm_tier1` が PASS すること
