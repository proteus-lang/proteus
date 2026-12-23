---
ID: 1198
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] 事前コンパイル済み Wasm32 標準ライブラリオブジェクト（`stdlib.wasm.o`）＆ 純 Scheme Wasm リンカ関数単位 `--gc-sections` 実装 (ID: 1198)

## 1. 概要 / Summary

Issue [#1197](closed/1000-1499/1197-unify-wasm-stdlib-tree-shaker-and-playground-compile-parity.md) で導入した「単一正本 `lib/core/` 定義単位 AST Tree-Shaker」の将来最適化ステップとして、正本 `lib/core/`（`WASM_STDLIB_SRCS`）を事前に一度だけ再配置可能 Wasm32 オブジェクト（`build/proteus_stdlib.wasm.o`）へコンパイルし、純粋 Scheme リンカ [wasm_linker.scm](../../src/backends/common/wasm_linker.scm) に**関数・データセクション単位の `--gc-sections`（デッドコード除去）およびマルチ TU リロケーションリンク機能**を実装する。

ネイティブ ELF64 経路の `build/proteus_stdlib_gc.o` ＋ `ld --gc-sections` と同じアーキテクチャを Wasm32 でも実現することで、CLI `--target=wasm-js` および `proteus-compiler.wasm` が毎回 stdlib 関数を再コンパイルするコストを削減し、かつ `lib/core/` 単一正本（SSOT）とゼロ外部ツールチェーン（`clang` / `wasm-ld` 不使用）を維持する。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
- 先行・関連 Issue:
  - [#1196 (Stage 4: ネイティブ Wasm32 バックエンド GC/ランタイム拡張 ＆ ゼロツールチェーン移行)](closed/1000-1499/1196-extend-native-wasm32-backend-gc-runtime-and-zero-toolchain-vm.md)（Closed）
  - [#1197 (単一正本 `lib/core/` 定義単位 Tree-Shaker 統合 ＆ Playground パリティ)](closed/1000-1499/1197-unify-wasm-stdlib-tree-shaker-and-playground-compile-parity.md)（Closed・前提）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [src/backends/common/wasm_linker.scm](../../src/backends/common/wasm_linker.scm)
- [ ] [src/backends/wasm/170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)
- [ ] [src/core/stdlib_shaker.scm](../../src/core/stdlib_shaker.scm)
- [ ] [src/driver/driver.scm](../../src/driver/driver.scm)
- [ ] [src/driver/wasm_compiler_main.scm](../../src/driver/wasm_compiler_main.scm)
- [ ] [mk/sources.mk](../../mk/sources.mk)
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] [tests/backend/](../../tests/backend/)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1198-precompiled-stdlib-wasm-object-and-linker-gc-sections`

1. <!-- TBD in /polish-issue: 再配置可能 Wasm32 オブジェクト（`.wasm.o`）のシンボル表・リロケーション形式設計 -->
2. <!-- TBD in /polish-issue: `src/backends/common/wasm_linker.scm` のマルチ TU リンク・関数/データ単位 `--gc-sections` 実装 -->
3. <!-- TBD in /polish-issue: `build/proteus_stdlib.wasm.o` ビルドルール・CLI/Playground 統合およびパリティ/サイズ/速度計測 -->

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] <!-- TBD in /polish-issue -->
