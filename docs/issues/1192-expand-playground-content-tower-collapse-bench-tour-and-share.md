---
ID: 1192
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Browser Playground Phase 2: コンテンツ拡充（二村射影 Tower Collapse 対決ベンチマーク・3 分体験ガイド・URL ハッシュ共有・Scheme ギャラリー＆CLI 再現連携） (ID: 1192)

## 1. 概要 / Summary

[Issue #1191](1191-enhance-playground-uiux-bilingual-editor-and-inspector.md) の UI/UX 刷新を基盤として、Proteus ならではの差分価値（部分評価・二村射影・安全性・再現性）をブラウザ上で体感できる Phase 2 コンテンツ拡充を行う（Zero-CDN・厳格 CSP 維持）。

- **二村射影（Tower Collapse）対決ベンチマーク**: 同一の `mini_rules` 規則をブラウザ内 Web Worker 上で汎用評価器 `rules_eval.wasm`（26,506 B）と Direct Cogen 特化 `mini_rules.wasm`（4,385 B）の双方に対して N 回連続実行し、バイナリサイズ比（約 6× 小型化）と実測スループット倍率をゼロ依存の CSS/SVG バーチャートで可視化する。
- **3 分体験ガイド（「Try Next」チェックリスト）**: (1) Scheme 評価 → (2) Fuel 超過・Timeout 強制終了＆自動再生成 → (3) PEG DSL 編集＆二村射影比較 → (4) 0-import 境界検査＆C ヘッダ確認、の 4 ステップ誘導 UI を備える。
- **サーバー不要 URL ハッシュ共有**: プリセット・ソース・入力・Fuel を Base64URL で URL フラグメントに格納・復元する（長さ上限・CWE-79 対策として `textContent` 描画のみ・初回実行時は安全な Fuel 上限を適用）。
- **Scheme サンプルギャラリー拡充 ＆ `scheme_eval.wasm` 強化**: クロージャ、高階リスト操作（`map` / `filter` / `fold` 等）、`tak`、クイックソート、サンドボックス実証サンプルを追加し、必要に応じて `scripts/playground_scheme_eval.scm` に基本プリミティブを追加・再ビルドする。
- **ローカル CLI 再現連携パネル**: 各プリセットに対応する `proteus build --target=wasm-js --emit-wat` / `proteus cogen` / `proteus guide` コマンドをコピーボタン付きで表示する。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
- 先行・前提 Issue:
  - [#1189 (`proteus-lang.org` 組み込み用 1 ページ・ブラウザ Playground UI 構築)](closed/1000-1499/1189-build-browser-playground-for-proteus-lang-org-site.md)（Closed）
  - [#1191 (Browser Playground Phase 1: UI/UX 刷新)](1191-enhance-playground-uiux-bilingual-editor-and-inspector.md)（Open）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [site/playground.html](../../site/playground.html)
- [ ] [site/playground.js](../../site/playground.js)
- [ ] [site/playground-worker.js](../../site/playground-worker.js)
- [ ] [site/styles.css](../../site/styles.css)
- [ ] [site/playground-assets/manifest.json](../../site/playground-assets/manifest.json)
- [ ] [scripts/playground_scheme_eval.scm](../../scripts/playground_scheme_eval.scm)
- [ ] [scripts/build_playground_assets.sh](../../scripts/build_playground_assets.sh)
- [ ] [scripts/verify_pages_site.py](../../scripts/verify_pages_site.py)
- [ ] [tests/backend/test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1192-expand-playground-content-tower-collapse-bench-tour-and-share`

TBD: `/polish-issue` で詳細化。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] TBD: `/polish-issue` で詳細化。
