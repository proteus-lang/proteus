---
ID: 1191
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-22
ブランチ: feat/1191-enhance-playground-uiux-bilingual-editor-and-inspector
---

# [FEAT/ENH] Browser Playground Phase 1: UI/UX 刷新（完全バイリンガル追従・プリセット連動構造化入力・エディタ補助・WAT/Cヘッダ インスペクタ強化） (ID: 1191)

## 1. 概要 / Summary

[site/playground.html](../../../../site/playground.html) において、**Zero-CDN・厳格 CSP（`script-src 'self' 'wasm-unsafe-eval'` / `worker-src 'self'` / `style-src 'self'`）**を維持したまま、初見ユーザーの離脱要因を解消し Proteus の技術的強みを一目で体感できるようにする Phase 1 UI/UX 刷新を完了した。

- **完全バイリンガル追従**: `site/app.js` の `applyLang` から `proteus:langchange` を発火させ、`site/playground.js` の `I18N` 辞書・`renderLocalizedUI()` でプリセット名（`titleJa`/`titleEn`）・説明文（`descJa`/`descEn`）・スニペット・入力ラベル・エンジン／状態バッジ・括弧バランス表示・境界テーブルヘッダを即座に同期。
- **4 段パイプラインストリップ＆説明バナー**: `Source` → `Residual / LIR` → `Wasm32 / WAT` → `ABI & Sandbox` から各パネルへジャンプ可能にし、`mini_rules` では特化 4,385 B / ライブ 26,506 B の色分けピル＋「特化ルールに戻す」ボタンを実装。
- **プリセット連動スニペット＆構造化入力**: `Basic Scheme`（未使用 `Inputs` 非表示・クロージャ例追加）、`PEG + mini_rules DSL`（4 項目フォーム双方向同期・ワンクリック判定ケース・`ALLOW`/`DROP`/`ALERT` 判定バナー）、`Export & Bounds (0-import)`（`readOnly` エディタ・`tier`/`amount`/`payload` フォーム・境界検査 PASS テーブル）。
- **ゼロ依存エディタ補助＆WAT/ABI インスペクタ**: 行番号ガター同期、`Tab` / `Shift+Tab` 2 スペースインデント、`Ln/Col`・括弧バランスチェック、コピー共通ヘルパ、WAT `(func ...` ジャンプ＆検索フィルタ（上限 500 行 / ウィンドウ 300・500 行 / 全文切替）、`.wasm`/`.wat` ダウンロード同期、第 4 タブ `C Header / JS`（`discount_rules.h`＋最小 JS ホストスニペット）。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 先行・後続 Issue:
  - [#1189 (`proteus-lang.org` 組み込み用 1 ページ・ブラウザ Playground UI 構築)](1189-build-browser-playground-for-proteus-lang-org-site.md)（Closed）
  - [#1192 (Browser Playground Phase 2: コンテンツ拡充)](../../1192-expand-playground-content-tower-collapse-bench-tour-and-share.md)（Open・後続）

---

## 3. セキュリティ要件・静的検証制約 / Security & Threat Model

- **CWE-79 (DOM XSS)**: `.innerHTML` 等の危険シンクおよびインライン `on*` / `style="..."` 属性はゼロ。動的 DOM は `createElement`・`textContent`・`classList`・`hidden` のみで構築。
- **厳格 CSP ＆ Zero-CDN**: `default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self'; style-src 'self'; img-src 'self' data:; font-src 'self'; connect-src 'self'; object-src 'none'; base-uri 'self'; form-action 'none';` を維持。
- **CWE-22 (Path Boundary)**: `scripts/verify_pages_site.py` の `asset_keys` に `"header"` を追加し、`manifest.json` からの参照を `site/playground-assets/` 配下に限定（負例テストで拒否確認済み）。
- **CWE-400 (UI フリーズ防止)**: WAT プレビューは既定 500 行・関数ジャンプ 300 行ウィンドウ・検索結果上限 500 行で保護。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [site/playground.html](../../../../site/playground.html)
- [x] [site/playground.js](../../../../site/playground.js)
- [x] [site/playground-worker.js](../../../../site/playground-worker.js)
- [x] [site/app.js](../../../../site/app.js)
- [x] [site/styles.css](../../../../site/styles.css)
- [x] [site/playground-assets/manifest.json](../../../../site/playground-assets/manifest.json)
- [x] [site/playground-assets/discount_rules.h](../../../../site/playground-assets/discount_rules.h)
- [x] [scripts/build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)
- [x] [scripts/verify_pages_site.py](../../../../scripts/verify_pages_site.py)
- [x] [tests/backend/test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)
- [x] [.github/workflows/pages.yml](../../../../.github/workflows/pages.yml)

---

## 5. 実装内容 / Implementation Summary

Target Branch: `feat/1191-enhance-playground-uiux-bilingual-editor-and-inspector`

1. `manifest.json` / `build_playground_assets.sh`: 全 3 プリセットに `descEn`/`descJa`、`discount` に `header: "playground-assets/discount_rules.h"` および `readOnlySource: true` を追加（既存 Wasm バイナリ無変更）。
2. `verify_pages_site.py`: `asset_keys` に `"header"` を追加し CWE-22 検査を拡張。
3. `.github/workflows/pages.yml`: HTTP スモークテスト対象に `/playground-assets/discount_rules.h` を追加。
4. `site/app.js`: `applyLang` 末尾に `proteus:langchange` カスタムイベントを追加。
5. `site/playground-worker.js`: 応答へ `engineKind`, `verdict`, `checks` を後方互換追加。
6. `site/playground.html` / `site/playground.js` / `site/styles.css`: 4 段パイプライン、説明バナー、動的スニペット、行番号＋`Tab`＋括弧バランスチェック、構造化入力双方向同期、`ALLOW`/`DROP`/`ALERT` 判定バナー、境界検査 PASS テーブル、WAT ツールバー（関数ジャンプ・検索・コピー・ダウンロード）、第 4 タブ `C Header / JS` を実装（ダーク/ライト・`<= 900px` 対応）。
7. `tests/backend/test_playground_site_e2e.sh`: マニフェスト拡張検証、負例 2 件（`header` CWE-22 / インライン `style`）、`node --check` 4 ファイル、クロージャスニペット（`add10(32) = 42`）、`discount_rules.h` ABI シンボル確認、HTTP 200 × 14 パスを追加。

---

## 6. 完了条件 / Success Criteria (DoD)

### 機能要件
- [x] `EN / 日本語` トグル切替時に全動的文言・ラベル・バッジ・境界テーブルが日英同期されること。
- [x] 4 段パイプラインストリップからエディタ／各プレビュータブへ移動できること。
- [x] プリセットごとに適切なスニペット・入力 UI・特化/ライブ切替・`readOnly`・境界検査テーブルが動作すること。
- [x] 行番号ガター同期・`Tab`/`Shift+Tab` インデント・`Ln/Col`・括弧バランスチェックが動作すること。
- [x] WAT 関数ジャンプ・検索フィルタ・ウィンドウ／全文切替・コピー・`.wasm`/`.wat` ダウンロードが動作すること。
- [x] `C Header / JS` タブに `discount_rules.h` と最小 JS ホスト呼び出しスニペットが表示・コピーできること。

### 品質・セキュリティゲート（実測結果）
- [x] `python3 scripts/verify_pages_site.py`: **PASS**（3 HTML files, 4 JS files, 10 required assets, playground manifest verified）
- [x] `python3 scripts/verify_public_claims.py --check`: **PASS**
- [x] `make test_playground_site_e2e`: **PASS**（全 4 グループ、負例 7 件、`node --check` 4/4、クロージャ `add10(32) = 42`、HTTP 200 × 14 パス）
- [x] `make test_wasm_js_e2e test_wasm_native_e2e`: **PASS**（4/4, 3/3）
- [x] `site/styles.css` 波括弧均衡: **PASS**（`218 == 218`）
- [x] `.github/workflows/pages.yml` `PyYAML` 検証 & `build_playground_assets.sh` 構文検証: **PASS**
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability && bash .githooks/pre-commit`: **PASS**（540 file(s), 27 tests, 168 `.sld`, 67 `.scm`）
- [x] 相対リンク実在・絶対ファイルシステムパス不在チェック: **PASS**
