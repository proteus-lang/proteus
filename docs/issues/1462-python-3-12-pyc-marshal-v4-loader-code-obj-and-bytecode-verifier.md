---
ID: 1462
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Python 3.12 .pyc ＆ marshal v4 ローダ・<py-code>・co_exceptiontable/co_linetable デコーダ ＆ バイトコード検証器（Phase VM-0） (ID: 1462)

## 1. 概要 / Summary
Proteus 上に **Python 3.12 専用バイトコード VM** を構築する最初のマイルストーン（**Phase VM-0**）として、CPython 3.12.3 が生成する `.pyc` バイナリを直接ロード・検証・逆アセンブルする基盤を実装する。

パーサ（[Issue #1467](1467-python-3-12-full-peg-grammar-token-emitter-and-ast-diff-oracle.md)）完成前でも、ホスト Python 3.12.3 が生成した本物の `.pyc` をそのまま VM（[Issue #1463](1463-python-3-12-vm-core-frame-object-model-and-tier0-opcodes.md)〜[Issue #1465](1465-python-3-12-vm-tier2-generators-pattern-matching-async-and-monitoring.md)）へ投入し、差分オラクルテストを回せる土台を整える。

対象範囲（サブシステム S1 ＆ S2）:
1. **`.pyc` コンテナヘッダ解析（16 バイト固定）**: Magic Number `0xcb 0x0d 0x0d 0x0a`（Python 3.12）、PEP 552 Bitfield（`0`: timestamp 型、`1`/`3`: hash 型）、`mtime`/`source_size` または 64-bit ハッシュ。
2. **`marshal` v4 デコーダ**: `FLAG_REF`（`0x80`）参照テーブル、および必須型タグ（`TYPE_NULL`, `TYPE_NONE`, `TYPE_FALSE`, `TYPE_TRUE`, `TYPE_STOPITER`, `TYPE_ELLIPSIS`, `TYPE_INT`, `TYPE_LONG`→Proteus `bignum`, `TYPE_BINARY_FLOAT`, `TYPE_BINARY_COMPLEX`, `TYPE_STRING`, `TYPE_UNICODE`, `TYPE_ASCII`/`SHORT_ASCII`, `TYPE_TUPLE`/`SMALL_TUPLE`, `TYPE_LIST`, `TYPE_DICT`, `TYPE_SET`/`FROZENSET`, `TYPE_REF`, `TYPE_CODE`）。
3. **コードオブジェクト `<py-code>`（全 21 `CodeType` 属性）**: `co_code`, `co_consts`, `co_names`, `co_varnames`, `co_cellvars`, `co_freevars`, `co_nlocals`, `co_argcount`, `co_posonlyargcount`, `co_kwonlyargcount`, `co_stacksize`, `co_flags`（`CO_OPTIMIZED`/`NEWLOCALS`/`VARARGS`/`VARKEYWORDS`/`NESTED`/`GENERATOR`/`COROUTINE`/`ASYNC_GENERATOR`）, `co_filename`, `co_name`, `co_qualname`, `co_firstlineno`, `co_linetable`, `co_exceptiontable` 等。
4. **Wordcode 2B・例外表・行番号表デコーダ**: `HAVE_ARGUMENT = 90`、`EXTENDED_ARG` (144、最大 3 連続連結)、非ゼロ `CACHE` 語数テーブル（12 命令: `LOAD_ATTR`: 9, `LOAD_GLOBAL`: 4, `STORE_ATTR`: 4, `CALL`: 3, `BINARY_OP`/`BINARY_SUBSCR`/`STORE_SUBSCR`/`COMPARE_OP`/`FOR_ITER`/`UNPACK_SEQUENCE`/`SEND`/`LOAD_SUPER_ATTR`: 各 1）、PEP 626 `co_exceptiontable` 可変長整数デコーダ（`(start, length, target, depth, push_lasti?)` 配列展開）、PEP 626/657 `co_linetable` デコーダ（`<source-span>` / `DualSourceSpan` 接続）。
5. **ロード時バイトコード静的検証器（CWE-20 / CWE-400 / CWE-502）**: 境界チェック、未定義タグ・無効 opcode・不正ジャンプ先・`CACHE` 語数不一致・範囲外インデックス・過大再帰深度／要素数を Fail-Closed 拒否。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-11 多言語フロントエンド設計書](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-22 言語ワークベンチ ＆ Direct Cogen 設計書](../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
  - [DSN-33-23 バイトコード VM・Tiered JIT ＆ メタトレーシング JIT 設計書](../designs/DSN-33-23-proteus_endogenous_meta_tracing_jit_architecture.md)
- 前提 Issue:
  - [Issue #1461 (Phase Py0: Python 3.12 フロントエンド受け入れ基盤)](closed/1000-1499/1461-python-3-12-frontend-preparation-token-peg-tokenizer-ast-legb.md)
- 後続 Issue:
  - [Issue #1463 (Phase VM-1: `<py-frame>`・最小オブジェクトモデル・Tier 0 命令)](1463-python-3-12-vm-core-frame-object-model-and-tier0-opcodes.md)
  - [Issue #1468 (Phase VM-5: バイトコードコンパイラ・`.pyc` シリアライザ)](1468-python-3-12-bytecode-compiler-pyc-serializer-and-proteus-py-driver.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/frontends/python/vm/pyc_marshal.scm`（新規: `.pyc` ヘッダ ＆ `marshal` v4 デコーダ）
- [ ] `src/frontends/python/vm/code_obj.scm`（新規: `<py-code>`・Wordcode/`CACHE`/`co_exceptiontable`/`co_linetable` デコーダ ＆ 検証器）
- [ ] `src/frontends/python/vm/disasm.scm`（新規: `dis.dis()` 互換逆アセンブラ）
- [ ] [mk/sources.mk](../../mk/sources.mk)（`PYTHON_VM_SOURCES` 追加、`PASSES_LIB` / `WASM_*_SRCS` から隔離）
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk) / [Makefile](../../Makefile)（`test_python_vm_loader`・`lint_sexpr` 配線）
- [ ] `tests/python/test_py312_pyc_marshal.scm`（新規）
- [ ] `tests/python/test_py312_dis_diff.sh`（新規: ホスト Python 3.12.3 `dis.dis()` 差分オラクル）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1462-python-3-12-pyc-marshal-loader-and-verifier`

> （`polish-issue` フェーズで定数上限・細部 API を確定予定）

1. `src/frontends/python/vm/pyc_marshal.scm` に 16B `.pyc` ヘッダ検証と `marshal` v4 デコーダ（`FLAG_REF`・CWE-400/502 深度/要素数上限付き）を実装する。
2. `src/frontends/python/vm/code_obj.scm` に `<py-code>` レコード、Wordcode/`EXTENDED_ARG`/`CACHE` 表、PEP 626 `co_exceptiontable`・PEP 626/657 `co_linetable` デコーダ、およびロード時バイトコード静的検証器を実装する。
3. `src/frontends/python/vm/disasm.scm` に `<py-code>` 逆アセンブラを実装し、ホスト Python 3.12.3 の `dis.dis()` と差分比較する。
4. `mk/sources.mk` へ `PYTHON_VM_SOURCES` を隔離配置し（`proteus-boot` / Wasm `+0 B`）、Zero-Gauche VM（`bin/proteus-vm`）で全テストを実行する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] CPython 3.12.3 が生成した複数 `.pyc`（timestamp 型 / hash 型・`bignum`・`float`・`complex`・`FLAG_REF` 共有・例外表・行番号表含む）をデコードし、`co_consts`/`co_names`/逆アセンブル結果が `dis.dis()` と 100% 一致すること
- [ ] 破損 `.pyc`（不正 magic・切り詰め・未定義 marshal タグ・範囲外 `FLAG_REF`/定数/変数・不正ジャンプ先・`CACHE` 語数不一致・過大深度）がすべて Fail-Closed 拒否されること
- [ ] `lint_sexpr` / `verify_zero_gauche` / `verify_module_headers` / `check_scheme_no_diff`（0 diff）および `test_python_vm_loader` が PASS すること
