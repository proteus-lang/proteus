---
ID: 1191
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Browser Playground Phase 1: UI/UX 刷新（完全バイリンガル追従・プリセット連動構造化入力・エディタ補助・WAT/Cヘッダ インスペクタ強化） (ID: 1191)

## 1. 概要 / Summary

`site/playground.html` において、Zero-CDN および厳格 CSP（`script-src 'self' 'wasm-unsafe-eval'` / `worker-src 'self'`）を維持したまま、初見ユーザーの迷いを解消し操作性を高める Phase 1 UI/UX 刷新を行う。

- **完全バイリンガル追従**: `data-ui-lang` 変更を監視・連動させ、プリセット名（`manifest.json` の `titleJa`/`titleEn`）・入力ラベル・説明文・状態バッジ・エラー文言をすべて日英切替に追従させる。
- **プリセット説明バナー ＆ パイプライン可視化ストリップ**: 各プリセットの動作概要と実行アセットを 1〜2 行で表示し、`Source` → `Residual / LIR` → `Wasm32` → `Web Worker Sandbox` の 4 段ストリップから対応プレビュータブへジャンプ可能にする。
- **プリセット連動スニペット ＆ 構造化入力フォーム**:
  - `Basic Scheme`: 未使用の `Inputs` 欄を非表示にし、Scheme スニペットを表示。
  - `PEG + mini_rules DSL`: `status` / `latency` / `port` / `is_external` の 4 入力フィールド＋ワンクリック判定テストケース（`ALERT` / `DROP` / `ALLOW` / 改変例）を追加し、テキスト入力と双方向同期。二村射影特化 Wasm（4,385 B）とライブ評価器（26,506 B）の切替を色分けバッジ＋「特化ルールに戻す」ボタンで明示。
  - `Export & Bounds (0-import)`: エディタを `readOnly`（参照コード明示）にし、`tier` / `amount` / `payload` の構造化入力＋境界検査結果（`NULL ctx = -1`, `BUFFER_TOO_SMALL = -5`, `FUEL_EXHAUSTED = -3`）の PASS バッジ付きテーブル表示を追加。
- **ゼロ依存エディタ補助**: 行番号ガター同期、`Tab` / `Shift+Tab` インデント（2 スペース）、フッタの `Ln/Col` カーソル表示およびリアルタイム括弧バランスチェック。
- **プレビューインスペクタ強化**: WAT `(func ...` 関数ジャンプ＆検索フィルタ、全文表示トグル、ソース／WAT／`.wasm` のコピー＆ダウンロード、C ヘッダ（`discount_rules.h`）および最小 JS ホスト呼び出しスニペットタブの追加。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
- 先行 Issue（Closed）:
  - [#1189 (`proteus-lang.org` 組み込み用 1 ページ・ブラウザ Playground UI 構築)](closed/1000-1499/1189-build-browser-playground-for-proteus-lang-org-site.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

- [ ] [site/playground.html](../../site/playground.html)
- [ ] [site/playground.js](../../site/playground.js)
- [ ] [site/app.js](../../site/app.js)
- [ ] [site/styles.css](../../site/styles.css)
- [ ] [site/playground-assets/manifest.json](../../site/playground-assets/manifest.json)
- [ ] [site/playground-assets/discount_rules.h](../../site/playground-assets/discount_rules.h)
- [ ] [scripts/build_playground_assets.sh](../../scripts/build_playground_assets.sh)
- [ ] [scripts/verify_pages_site.py](../../scripts/verify_pages_site.py)
- [ ] [tests/backend/test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1191-enhance-playground-uiux-bilingual-editor-and-inspector`

TBD: `/polish-issue` で詳細化。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] TBD: `/polish-issue` で詳細化。
