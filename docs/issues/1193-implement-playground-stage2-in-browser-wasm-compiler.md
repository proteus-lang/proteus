---
ID: 1193
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Browser Playground Phase 3 (Stage 2): ブラウザ内 LIR → Wasm32 リアルタイムコンパイラ（proteus-mini-compiler.wasm）実装 (ID: 1193)

## 1. 概要 / Summary

`site/playground-worker.js` に予約済みのメッセージ契約 `type: "compile"` を実体化し、編集された Scheme / ミニ DSL コードを**ブラウザ内の Web Worker 上でリアルタイムに Wasm32 バイナリおよび WAT テキストへコンパイル・即時実行**する Stage 2 を実装する。

- **最小セルフビルド・コンパイラの Wasm32 化**: リーダー → 最小 Nanopass/LIR → `170_backend_wasm.scm` / `170b_wasm_isel.scm` / `170c_wasm_wat.scm` を組み合わせ、`site/playground-assets/proteus-mini-compiler.wasm` として出力する。
- **Worker `type: "compile"` 契約の有効化**: ユーザー入力ソースをコンパイルし、生成された `.wasm` バイナリ・`.wat` テキスト・LIR を返却する。生成されたモジュールはその場で実行・検証し、ダウンロード可能にする。
- **安全性・厳格 CSP 維持**: `script-src 'self' 'wasm-unsafe-eval'` / `worker-src 'self'` 下で動作させ、コンパイル時間・メモリ・出力サイズ上限（CWE-400）および Worker 強制終了・再生成を担保する。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
- 先行・前提 Issue:
  - [#1188 (LIR → Wasm32 ホスト抽象化 `--target=wasm-js` ＆ WAT プレビュー出力)](closed/1000-1499/1188-implement-wasm-js-host-abstraction-and-wat-preview-backend.md)（Closed）
  - [#1189 (`proteus-lang.org` 組み込み用 1 ページ・ブラウザ Playground UI 構築)](closed/1000-1499/1189-build-browser-playground-for-proteus-lang-org-site.md)（Closed）
  - [#1191 (Browser Playground Phase 1: UI/UX 刷新)](1191-enhance-playground-uiux-bilingual-editor-and-inspector.md)（Open）
  - [#1192 (Browser Playground Phase 2: コンテンツ拡充)](1192-expand-playground-content-tower-collapse-bench-tour-and-share.md)（Open）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [src/backends/wasm/170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)
- [ ] [src/backends/wasm/170b_wasm_isel.scm](../../src/backends/wasm/170b_wasm_isel.scm)
- [ ] [src/backends/wasm/170c_wasm_wat.scm](../../src/backends/wasm/170c_wasm_wat.scm)
- [ ] [src/driver/driver.scm](../../src/driver/driver.scm)
- [ ] [scripts/build_playground_assets.sh](../../scripts/build_playground_assets.sh)
- [ ] [site/playground-worker.js](../../site/playground-worker.js)
- [ ] [site/playground.js](../../site/playground.js)
- [ ] [site/playground.html](../../site/playground.html)
- [ ] [site/playground-assets/manifest.json](../../site/playground-assets/manifest.json)
- [ ] [scripts/verify_pages_site.py](../../scripts/verify_pages_site.py)
- [ ] [tests/backend/test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1193-implement-playground-stage2-in-browser-wasm-compiler`

TBD: `/polish-issue` で詳細化。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] TBD: `/polish-issue` で詳細化。
