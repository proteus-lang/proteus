---
ID: 1465
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Python 3.12 VM Tier 2（ジェネレータ/yield from・PEP 634 match/case・async/await・PEP 669 sys.monitoring/dis 互換）（Phase VM-3） (ID: 1465)

## 1. 概要 / Summary
[Issue #1464](1464-python-3-12-vm-tier1-closures-oop-exceptions-with-import-and-intrinsics.md) の Tier 1 VM を拡張し、Python 3.12 の全 119 基本命令および PEP 669 監視フック（`INSTRUMENTED_*` 237–254）を網羅する **Tier 2（Phase VM-3）** を実装する（サブシステム S4 Tier 2）。

専用ヒープ `<py-frame>` を活かし、Scheme の `call/cc` に依存せず Wasm32・軽量ランタイムでも決定論的に中断・再開するジェネレータ／コルーチン機構を提供する。

対象範囲:
1. **ジェネレータ ＆ `yield from`（ゼロ `call/cc`）**: `RETURN_GENERATOR`, `YIELD_VALUE`, `SEND`, `END_SEND`, `GET_YIELD_FROM_ITER`, `CLEANUP_THROW`、および `.send()` / `.throw()` / `.close()` / `StopIteration.value` / `GeneratorExit`。
2. **PEP 634 構造的パターンマッチング**: `MATCH_MAPPING`, `MATCH_SEQUENCE`, `MATCH_KEYS`, `MATCH_CLASS`, `GET_LEN`。
3. **`async` / `await` ＆ 非同期イテレータ／`async with`**: `GET_AITER`, `GET_ANEXT`, `GET_AWAITABLE`, `BEFORE_ASYNC_WITH`, `END_ASYNC_FOR`, `INTERPRETER_EXIT`（将来の Synapse M:N 並行ランタイム統合フック付き）。
4. **PEP 669 `sys.monitoring` ＆ フレーム/逆アセンブル互換**: `INSTRUMENTED_*`（opcode 237–254）ディスパッチ、`sys._getframe()` / `frame.f_lasti` / `dis` 互換ビュー、および `co_linetable` に基づく精密な行・列トレースバック復元。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-11 多言語フロントエンド設計書](../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-37 Synapse 二面並行ランタイム設計書](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)
- 前提 Issue:
  - [Issue #1464 (Phase VM-2: Tier 1 クロージャ・OOP・例外・with・import・Intrinsics)](1464-python-3-12-vm-tier1-closures-oop-exceptions-with-import-and-intrinsics.md)
- 後続 Issue:
  - [Issue #1466 (Phase VM-4: Meta-Tracing JIT・インラインキャッシュ・Direct Cogen 統合)](1466-python-3-12-vm-meta-tracing-jit-inline-cache-and-direct-cogen.md)
  - [Issue #1468 (Phase VM-5: バイトコードコンパイラ・`proteus-py` 統合)](1468-python-3-12-bytecode-compiler-pyc-serializer-and-proteus-py-driver.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/frontends/python/runtime/generators.scm`（新規: generator / coroutine / async_generator ＆ `.send`/`.throw`/`.close`）
- [ ] `src/frontends/python/runtime/monitoring.scm`（新規: PEP 669 `sys.monitoring` イベントフック ＆ `sys._getframe` 互換）
- [ ] `src/frontends/python/vm/eval.scm`（拡張: Tier 2 約 34 命令 ＋ `INSTRUMENTED_*`）
- [ ] [mk/sources.mk](../../mk/sources.mk) / [mk/test_compiler.mk](../../mk/test_compiler.mk) / [Makefile](../../Makefile)（`test_python_vm_tier2`・`lint_sexpr` 配線）
- [ ] `tests/python/test_py312_vm_tier2.scm` / `tests/python/test_py312_vm_tier2_diff.sh`（新規）
- [ ] [docs/designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md)（Python `async`/`await` ヒープ `<py-frame>` コルーチンと Synapse M:N スケジューラの接続境界追記）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1465-python-3-12-vm-tier2-generators-async-monitoring`

> （`polish-issue` フェーズで `async` イベントループ連携境界と `INSTRUMENTED_*` 有効/無効切替コストを確定予定）

1. `<py-frame>` の `f_state`（`'suspended` / `'executing` / `'completed`）・`f_lasti`・`f_sp` を用いたジェネレータ・`yield from` 実行器を実装する。
2. PEP 634 `MATCH_*` ＆ `GET_LEN` 命令を実装する。
3. `async`/`await`・`async for`・`async with` の基本駆動（軽量スケジューラ＋Synapse 接続境界）を実装する。
4. `INSTRUMENTED_*`（237–254）と `sys.monitoring` / `sys._getframe()` / `f_lasti` フックを配線し、CPython 3.12.3 `.pyc` 差分検証を行う。
5. 実装時に [DSN-37](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md) へ Python `async`/`await`（ヒープ `<py-frame>`）と Synapse M:N スケジューラの接続境界を追記する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] Python 3.12 の全 119 基本命令が未実装ゼロとなり、ジェネレータ・`yield from`・`.send`/`.throw`/`.close`・PEP 634 `match`/`case`・`async`/`await` の `.pyc` 実行結果が CPython 3.12.3 と 100% 一致すること
- [ ] `sys.monitoring`（行・呼出・復帰・例外イベント）と `sys._getframe().f_lasti` が機能すること
- [ ] `lint_sexpr` / `verify_zero_gauche` / `verify_module_headers` / `check_scheme_no_diff`（0 diff）および `test_python_vm_tier2` が PASS すること
- [ ] [DSN-37](../designs/DSN-37-synapse_dual_plane_concurrent_runtime_architecture.md) に Python `async`/`await` と Synapse M:N 並行ランタイムの接続境界が追記されていること
