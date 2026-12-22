---
ID: 1194
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Wasm 化 Stage 2: 本物の `proteus-vm.wasm`（`wasm-minimal` プロファイル）ビルド ＆ Browser Playground 統合 (ID: 1194)

## 1. 概要 / Summary

[Issue #1193](closed/1000-1499/1193-extend-c99-wasm-via-c-gc-host-osal-and-hexp.md) の `--target=wasm-js-via-c` 基盤（コピー GC・`:wasm-js` OSAL/VFS・Host Export テーブル）を利用し、Playground 専用の簡易評価器 `scheme_eval.wasm` ではなく、**本物の `proteus-vm`（バイトコードコンパイラ・VM・R7RS マクロ展開器・数値タワー）**を `proteus-vm.wasm` としてビルドし Browser Playground へ統合する。

- `PROTEUS_LIB_PROFILE=wasm-minimal`（POSIX ソケット・プロセス・スレッド系を除外した最小 R7RS コア）を定義。
- `src/vm/bytecode_isa.scm` / `bytecode_compiler.scm` / `bytecode_vm.scm` / `lib/core/eval.scm` を単一 TU として `--target=wasm-js-via-c` でビルドし、埋め込み VFS 経由でコア `.sld` をロード。
- Browser Playground の Scheme 実行エンジンを `proteus-vm.wasm` へ切り替え、本物の `syntax-rules`・`define-library`・多値・数値タワー・正確な診断・コピー GC（`tak(12,6,0)` 等）をブラウザ上で稼働させる。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
- 先行・後続 Issue:
  - [#1184 (インタプリタのモジュラー分割ビルド ＆ `minimal`/`standard`/`full` プロファイル導入)](closed/1000-1499/1184-modularize-proteus-interpreter-build-and-add-lib-profiles.md)（Closed）
  - [#1189 (`proteus-lang.org` 組み込み用 1 ページ・ブラウザ Playground UI 構築)](closed/1000-1499/1189-build-browser-playground-for-proteus-lang-org-site.md)（Closed）
  - [#1192 (Browser Playground Phase 2: コンテンツ拡充)](closed/1000-1499/1192-expand-playground-content-tower-collapse-bench-tour-and-share.md)（Closed）
  - [#1193 (Stage 1: C99 バックエンド `--target=wasm-via-c` 拡張)](closed/1000-1499/1193-extend-c99-wasm-via-c-gc-host-osal-and-hexp.md)（Closed・前提）
  - [#1195 (Stage 3: 本物の `proteus-compiler.wasm` ＆ リアルタイムコンパイル)](1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)（Open・後続）
  - [#1196 (Stage 4: ネイティブ Wasm32 バックエンド GC/ランタイム拡張)](1196-extend-native-wasm32-backend-gc-runtime-and-zero-toolchain-vm.md)（Open・後続）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [mk/sources.mk](../../mk/sources.mk)
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] [src/vm/bytecode_vm.scm](../../src/vm/bytecode_vm.scm)
- [ ] [src/vm/bytecode_compiler.scm](../../src/vm/bytecode_compiler.scm)
- [ ] [lib/core/eval.scm](../../lib/core/eval.scm)
- [ ] [src/driver/vm_main.scm](../../src/driver/vm_main.scm)
- [ ] [scripts/build_playground_assets.sh](../../scripts/build_playground_assets.sh)
- [ ] [site/playground-worker.js](../../site/playground-worker.js)
- [ ] [site/playground.js](../../site/playground.js)
- [ ] [site/playground-assets/manifest.json](../../site/playground-assets/manifest.json)
- [ ] [tests/backend/test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1194-build-real-proteus-vm-wasm-via-c-and-integrate-playground`

TBD: `/polish-issue` で詳細化。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] TBD: `/polish-issue` で詳細化。
