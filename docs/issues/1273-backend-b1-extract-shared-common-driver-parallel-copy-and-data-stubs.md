---
ID: 1273
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Backend Phase B1: `src/backends/common/` への共通ドライバ・並列コピー・静的データ／スタブ SSOT 抽出 (ID: 1273)

## 1. 概要 / Summary
x86-64・AArch64・Portable C の各バックエンドに 3 重コピーされている横断インフラ（ブロックパラメータ事前スキャン、`%lir-program` メタ句抽出、関数単位 `c-tu`/`gc-mode` 例外安全切替、並列コピー解消、`(data ...)` チャンク正規化、`__proteus_slow_*` トランポリン定義表）を [src/backends/common/](../../src/backends/common/) および [lir_parallel_move.scm](../../src/lir/lir_parallel_move.scm) へ抽出・統一する。

一方、ISA 固有の命令選択・レジスタ制約・ターゲット Peephole 規則は無理に共通化せず、各バックエンドに保持する線引きとする。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-13 型付き機械語 LIR・2層 Dialect 分離・ゼロコスト ABI ＆ 多重ターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)（§5.5, §7）
  - [DSN-33-50 C99 ↔ Scheme シームレス双方向連携アーキテクチャ設計書](../designs/DSN-33-50-proteus_seamless_c99_scheme_bidirectional_interop_architecture.md)
  - 前提完了 Issue: [Issue #1268](closed/1000-1499/1268-polyglot-f0a-lir-program-accessors-func-attrs-and-merger.md)（F0-a）、[Issue #1269](closed/1000-1499/1269-polyglot-f0b-per-function-c99-scheme-dispatch-in-lir-and-backends.md)（F0-b）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [src/backends/common/](../../src/backends/common/)（`backend_driver.scm`, `data_and_stubs.scm` 新設）
- [ ] [lir_parallel_move.scm](../../src/lir/lir_parallel_move.scm)
- [ ] [src/backends/x86_64/](../../src/backends/x86_64/)
- [ ] [150_backend_aarch64.scm](../../src/backends/aarch64/150_backend_aarch64.scm)
- [ ] [160_backend_c.scm](../../src/backends/c/160_backend_c.scm)
- [ ] [sources.mk](../../mk/sources.mk)
- [ ] [module_header.scm](../../src/core/module_header.scm)
- [ ] [c_driver_module_header.scm](../../src/core/c_driver_module_header.scm)
- [ ] [tests/backend/](../../tests/backend/)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `refactor/1273-backend-b1-shared-common-driver-and-stubs`

1. （`polish-issue` で詳細化）`src/backends/common/backend_driver.scm` を新設し、ブロックパラメータ表構築・LIR 関数走査・メタ句ディスパッチ・例外安全 `with-fn-*` ラッパを共通化する。
2. （`polish-issue` で詳細化）`emit-arm-parallel-copy` / `emit-c-parallel-copy` の独自実装を `src/lir/lir_parallel_move.scm` へ統一する。
3. （`polish-issue` で詳細化）`src/backends/common/data_and_stubs.scm` を新設し、`(data ...)` チャンク正規化および `__proteus_slow_*` スタブカタログを SSOT 化する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `polish-issue` で詳細な完了条件を確定し、全項目を検証・PASS させること
- [ ] `make check_scheme_no_diff` 0 差分および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
- [ ] `WASM_COMPILER_SRCS` / `WASM_CODEGEN_PREVIEW_SRCS` 互換性を維持すること
