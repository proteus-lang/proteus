---
ID: 1236
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Playground: x86-64 / AArch64 / C バックエンドのコード生成プレビュー追加（遅延ロード Wasm 分離） (ID: 1236)

## 1. 概要 / Summary
Playground のインスペクタに `x86-64` / `AArch64` アセンブリおよび Portable `C` バックエンドのコード生成テキストプレビューを追加する。既存の `proteus-compiler.wasm`（約 9.1 MB）の肥大化を防ぐため、プレビュー専用 Wasm モジュールへ分離してタブ選択時のみ遅延ロードし、出力サイズ上限（CWE-400 対策）付きで安全に表示する（Step 3）。

---

## 2. トレーサビリティ / Traceability
- 関連 Issue: [1199](closed/1000-1499/1199-unify-wasm-compile-pipeline-and-slim-browser-driver.md), [1201](closed/1000-1499/1201-eliminate-wasm-compiler-manual-slicing-via-linker-gc-sections.md), [1229](closed/1000-1499/1229-rebuild-wasm-artifacts-and-playground-assets-after-1217-1223.md)
- 関連資料: （`polish-issue` で詳細化）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [mk/sources.mk](../../mk/sources.mk)
- [ ] [mk/build.mk](../../mk/build.mk)
- [ ] [src/backends/x86_64/140_backend_x86_64.scm](../../src/backends/x86_64/140_backend_x86_64.scm)
- [ ] [src/backends/aarch64/150_backend_aarch64.scm](../../src/backends/aarch64/150_backend_aarch64.scm)
- [ ] [src/backends/c/160_backend_c.scm](../../src/backends/c/160_backend_c.scm)
- [ ] [src/driver/wasm_compiler_main.scm](../../src/driver/wasm_compiler_main.scm)
- [ ] [scripts/build_playground_assets.sh](../../scripts/build_playground_assets.sh)
- [ ] [site/playground.html](../../site/playground.html)
- [ ] [site/playground.js](../../site/playground.js)
- [ ] [site/playground-worker.js](../../site/playground-worker.js)
- [ ] [tests/backend/test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1236-playground-multi-target-codegen-preview-x86-aarch64-c`

1. （`polish-issue` で詳細化）プレビュー専用 Wasm モジュール構成（`C` / `AArch64` / `x86-64`、ELF アセンブラ除外・ピープホール有無のサイズ検討）および遅延ロード方式の設計。
2. （`polish-issue` で詳細化）出力サイズ上限（CWE-400 対策、256 KiB トランケート）付きインメモリテキスト生成プロトコルの実装。
3. （`polish-issue` で詳細化）Playground 右パネルへのタブ／ターゲット切替 UI と E2E テストの追加。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] （`polish-issue` で詳細化）既存の `proteus-compiler.wasm` の初回ロードを肥大化させず、`x86-64` / `AArch64` / `C` プレビューが遅延ロードで安全に表示されること。
- [ ] （`polish-issue` で詳細化）関連テスト・E2E・品質ゲートが PASS すること。
