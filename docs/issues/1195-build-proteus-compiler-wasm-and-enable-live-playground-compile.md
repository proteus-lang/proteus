---
ID: 1195
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Wasm 化 Stage 3: 本物の `proteus-compiler.wasm`（`--target=wasm-via-c`）ビルド ＆ Playground リアルタイム Wasm32 / Direct Cogen コンパイル統合 (ID: 1195)

## 1. 概要 / Summary

[Issue #1193](closed/1000-1499/1193-extend-c99-wasm-via-c-gc-host-osal-and-hexp.md) / [Issue #1194](closed/1000-1499/1194-build-real-proteus-vm-wasm-via-c-and-integrate-playground.md) の基盤上に、**本物の Proteus コンパイラ＋Direct Cogen** をスリム構成 `wasm-compiler` プロファイルとして `--target=wasm-js-via-c` でビルドし、Browser Playground の予約済み Worker 契約 `type: "compile"` を実体化する。

- `wasm-compiler` プロファイル（軽量 `COMPILER_BASE`＋`src/frontends/scheme/`＋`src/lir/`＋`src/backends/wasm/`＋`src/peg/`＋`src/workbench/cogen.scm`、x86-64/AArch64/C99 バックエンドおよび重厚な Axiom ソルバを除外）を定義し、`site/playground-assets/proteus-compiler.wasm` を生成。
- ブラウザ内 Web Worker 上で、ユーザーが編集した Scheme コードを**リアルタイムに LIR / WAT / 実行可能 `.wasm` へコンパイル・即実行・ダウンロード**可能にする。
- ユーザーが編集した PEG 文法＋`mini_rules` ルールに対して、**ブラウザ内で本物の Direct Cogen（第 1 二村射影）を走らせ、編集後のルール専用 `.wasm` をその場で生成して Tower Collapse 比較**できるようにする。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
- 先行・後続 Issue:
  - [#1188 (LIR → Wasm32 ホスト抽象化 `--target=wasm-js` ＆ WAT プレビュー出力)](closed/1000-1499/1188-implement-wasm-js-host-abstraction-and-wat-preview-backend.md)（Closed）
  - [#1189 (`proteus-lang.org` 組み込み用 1 ページ・ブラウザ Playground UI 構築)](closed/1000-1499/1189-build-browser-playground-for-proteus-lang-org-site.md)（Closed）
  - [#1192 (Browser Playground Phase 2: コンテンツ拡充)](closed/1000-1499/1192-expand-playground-content-tower-collapse-bench-tour-and-share.md)（Closed）
  - [#1193 (Stage 1: C99 バックエンド `--target=wasm-via-c` 拡張)](closed/1000-1499/1193-extend-c99-wasm-via-c-gc-host-osal-and-hexp.md)（Closed・前提）
  - [#1194 (Stage 2: 本物の `proteus-vm.wasm` ビルド ＆ Playground 統合)](closed/1000-1499/1194-build-real-proteus-vm-wasm-via-c-and-integrate-playground.md)（Closed・前提）
  - [#1196 (Stage 4: ネイティブ Wasm32 バックエンド GC/ランタイム拡張)](1196-extend-native-wasm32-backend-gc-runtime-and-zero-toolchain-vm.md)（Open・後続）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [mk/sources.mk](../../mk/sources.mk)
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] [src/driver/driver.scm](../../src/driver/driver.scm)
- [ ] [src/workbench/cogen.scm](../../src/workbench/cogen.scm)
- [ ] [src/backends/wasm/170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)
- [ ] [src/backends/wasm/170c_wasm_wat.scm](../../src/backends/wasm/170c_wasm_wat.scm)
- [ ] [scripts/build_playground_assets.sh](../../scripts/build_playground_assets.sh)
- [ ] [site/playground-worker.js](../../site/playground-worker.js)
- [ ] [site/playground.js](../../site/playground.js)
- [ ] [site/playground.html](../../site/playground.html)
- [ ] [site/playground-assets/manifest.json](../../site/playground-assets/manifest.json)
- [ ] [tests/backend/test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1195-build-proteus-compiler-wasm-and-enable-live-playground-compile`

TBD: `/polish-issue` で詳細化。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] TBD: `/polish-issue` で詳細化。
