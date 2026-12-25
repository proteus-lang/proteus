---
ID: 1243
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Gauche 0.9.15 Phase G4: Boehm GC 8.2.4 自前コンパイルによる外部 `libgc` 依存撤廃 (ID: 1243)

## 1. 概要 / Summary
[DSN-33-47](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md) の Phase G4 として、Gauche 同梱の Boehm GC 8.2.4（`gc/` 配下全ソース）を `proteus-cc` で自前コンパイルし、外部 `libgc` への依存を完全撤廃する。

## 2. トレーサビリティ / Traceability
- 関連設計書: [DSN-33-47](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)
- 前提 Issue: [1242](1242-gauche-phase-g3-core-check-and-cross-bootstrap-ddc.md)

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/frontends/c99/`（Boehm GC が利用する GNU C / `pthread` / シグナルハンドラ・スタック走査構文対応）
- [ ] `src/backends/x86_64/`（保守的 GC が要求するレジスタ退避・スタック走査互換）
- [ ] `tests/c99/`（`gctest` 実行検証）

## 4. 完了条件 / Success Criteria (DoD)
- *(To be finalized in `polish-issue`)*
- [ ] `proteus-cc` でコンパイルした Boehm GC 単体テスト（`gctest`）が PASS すること
- [ ] 外部 `libgc` なしでリンクした `src/gosh` が全 51 コアテストスイートを PASS すること
