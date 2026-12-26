---
ID: 1224
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-23
ブランチ: feat/1224-playground-ui-bugfixes-dynamic-sizes-and-general-terminology
---

# [FEAT/ENH] Browser Playground UI/UX 改善 Phase 1: 既存 UI バグ修正・Wasm サイズ表記の動的同期・専門用語の一般化（日英） (ID: 1224)

## 1. 概要 / Summary
`site/playground.html`（`https://proteus-lang.org/playground.html`）における既存の UI・データ不整合バグ 4 点を修正し、初見ユーザー向けに専門用語・内部ターゲット名・不自然な直訳表現を日英双方で一般用語ベースへ統一した。

### 既存 UI・データ不整合バグ修正（4 点）
1. **プレビュータブの CSS クラス名不一致**: `site/playground.html` の `class="tab-btn"` を `class="tab-button"` へ修正し、定義済みスタイルが正しく適用されるようにした。
2. **ハードコードされた古い Wasm バイト数表記**: `site/playground.js`・`site/playground-assets/manifest.json`・`scripts/build_playground_assets.sh` の古い値 `4,385 B` / `31,242 B` を撤廃し、`manifest.json` からの動的参照・`formatBytes()`（KB/MB 併記）へ統一した。
3. **未定義 CSS 変数 `var(--bg-soft)` の参照**: `site/styles.css` の `.pg-fallback-wrap` を定義済みの `var(--bg-elevated)` へ置換した。
4. **エディタ行折り返し時のガターズレ**: `.pg-textarea` に `white-space: pre; overflow-x: auto; tab-size: 2;` を追加し、`#pg-gutter` との行位置ずれを解消した。

### 専門用語の一般化（日英）
- **プリセット名**:
  - `proteus-vm (R7RS)` → `Scheme 実行環境 (R7RS 準拠 VM)` / `Scheme (R7RS VM)`
  - `PEG + mini_rules DSL` → `独自ルール言語の高速化 (PEG → Wasm)` / `Custom Rule DSL (PEG → Wasm)`
  - `輸出 & 境界検査 (0-import)` → `独立 Wasm ライブラリ & 安全性テスト` / `Standalone Wasm Library & Safety Checks`（「輸出」の不自然な直訳を解消）
- **ツールバー・バッジ**:
  - `実行` / `Wasm へコンパイル` → `即時実行` / `Wasm にコンパイル`
  - `Fuel` → `最大ステップ数 (Fuel)` / `Step Limit (Fuel)`
  - `— imports` → `外部依存: N 件`（0 件時は `外部依存ゼロ (0)` / `0 imports (standalone)`）
- **パイプライン・タブ・エンジンピル・ベンチマーク・スニペット・入力ラベル**:
  - パイプライン 2〜4 を `2. 中間表現・最適化 (LIR)` / `3. 生成 Wasm (WAT)` / `4. C/JS 連携・安全性` へ一般化
  - `proteus-vm.wasm (:wasm-js)` 等の内部ターゲット名を一般向けモード表記（`VM 実行モード (R7RS)` 等）へ整理
  - `二村射影` / `Tower Collapse` は見出しでは一般表現（`ルール専用 Wasm（事前特化）` / `汎用評価器 vs ルール専用 Wasm 速度比較（二村射影）`）を主とし、カッコ・解説内で補足
  - `tak(12,6,0) GC`・`数値タワー`・`guard / values`・`syntax-rules`・`define-library`・`生入力` を分かりやすい日英表現へ整理

---

## 2. トレーサビリティ / Traceability
- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 先行・後続 Issue:
  - [#1191 (Browser Playground Phase 1: UI/UX 刷新)](1191-enhance-playground-uiux-bilingual-editor-and-inspector.md)（Closed）
  - [#1192 (Browser Playground Phase 2: コンテンツ拡充)](1192-expand-playground-content-tower-collapse-bench-tour-and-share.md)（Closed）
  - [#1195 (proteus-compiler.wasm ＆ ライブコンパイル統合)](1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)（Closed）
  - [#1196 (ネイティブ Wasm32 バックエンド拡張)](1196-extend-native-wasm32-backend-gc-runtime-and-zero-toolchain-vm.md)（Closed）
  - [#1225 (Browser Playground UI/UX 改善 Phase 2: Tip/Hint・解説・用語集・Tour)](1225-playground-tips-hints-contextual-guides-glossary-and-tour.md)（Closed・後続）
  - [#1226 (Browser Playground UI/UX 改善 Phase 3: レイアウト・進捗・修復・a11y)](1226-playground-layout-progress-cancel-error-recovery-and-a11y.md)（Closed・後続）

---

## 3. セキュリティ要件・静的検証制約 / Security & Threat Model
- **CWE-79 (DOM XSS)**: すべてのローカライズ済みラベル・バイトサイズ・依存数バッジは `textContent` のみで更新し、`.innerHTML`・インライン `style`・インライン `on*` イベントハンドラはゼロ。
- **厳格 CSP ＆ Zero-CDN**: `site/playground.html` の CSP を無変更で維持。`localStorage` 不使用。
- **CWE-20 (入力・数値フォーマット検証)**: `formatBytes(bytes)` / `formatImports(count)` は非有限値・負数入力時に安全なフォールバック表記（`— B` / `外部依存: —` / `— imports`）を返すことを Node.js 単体チェックで確認済み。
- **アセット整合性**: `manifest.json` のメタデータ更新（`titleEn`/`titleJa`/`descEn`/`descJa`）で `wasmBytes` / `runnerWasmBytes` / `watLines` / `imports` を改変せず、`verify_pages_site.py` および `test_playground_site_e2e.sh` のサイズ一致検証が全 PASS。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [playground.html](../../../../site/playground.html)
- [x] [playground.js](../../../../site/playground.js)
- [x] [styles.css](../../../../site/styles.css)
- [x] [manifest.json](../../../../site/playground-assets/manifest.json)
- [x] [build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)
- [x] [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)
- [x] [verify_pages_site.py](../../../../scripts/verify_pages_site.py)（検証対象として変更不要を確認）

---

## 5. 実装内容 / Implementation Summary
Target Branch: `feat/1224-playground-ui-bugfixes-dynamic-sizes-and-general-terminology`

1. `site/playground.html`: `#pg-tab-{wat,lir,abi,info}` を `class="tab-button"` へ修正し日英ラベルを付与。`#pg-pipeline`・`#pg-run`・`#pg-compile`・`Fuel`・`Timeout`・`#pg-engine-pill` 初期値・`#pg-input-label` を一般用語へ更新。
2. `site/styles.css`: `.pg-fallback-wrap` の `var(--bg-soft)` を `var(--bg-elevated)` へ置換。`.pg-textarea` に `white-space: pre; overflow-x: auto; tab-size: 2;` を追加。
3. `scripts/build_playground_assets.sh` & `site/playground-assets/manifest.json`: `mini_rules` 説明文を実測サイズ（`6,684 B` / `85,219 B`）および動的生成式へ変更し、`discount` から `"輸出"` を撤廃、全 3 プリセットの `titleEn`/`titleJa`/`descEn`/`descJa` を一般用語へ統一。
4. `site/playground.js`: `formatBytes` / `formatImports` / `setMetrics` を追加し、`lastWasmBytes` / `lastImportCount` による日英切替時のバッジ再描画と `setEnginePill()` での `manifest.json` 動的サイズ生成を実装。`I18N.{ja,en}` の各種ラベル・エンジン名・ツアー手順・ベンチ見出し・スニペット名・`infoPre` サイズ表記を更新。
5. `tests/backend/test_playground_site_e2e.sh`: `.tab-btn` 0 件／`.tab-button` 4 件、`--bg-soft` 0 件・CSS 波括弧均衡・`white-space: pre;`、古い直書きサイズ（`4,385` / `31,242`）0 件・`"輸出"` 0 件、`manifest.json` `mini_rules` 説明文と実測バイト数の一致検証を追加。

---

## 6. 完了条件 / Success Criteria (DoD)

### 機能要件
- [x] プレビュータブ 4 個（`WAT` / `LIR` / `C/JS` / `Wasm 概要`）に `.tab-button` スタイルが適用されていること
- [x] `manifest.json`・`build_playground_assets.sh`・`playground.js` の Wasm サイズ表記に古い直書き値（`4,385` / `31,242`）が残っておらず、実測サイズと完全に同期して KB/MB 併記されること
- [x] `.pg-fallback-wrap` が定義済み CSS 変数 `var(--bg-elevated)` を参照し、`--bg-soft` が 0 件であること
- [x] `.pg-textarea` に `white-space: pre; overflow-x: auto; tab-size: 2;` が指定され、折り返しによる `#pg-gutter` ズレが解消されていること
- [x] 日英（`EN / 日本語`）トグル切替時にプリセット名・エンジンピル・バッジ（サイズ・外部依存数）・パイプライン・タブ・ベンチマーク見出し・スニペット名がすべて一般用語で即時更新されること

### 品質・セキュリティゲート（実測結果）
- [x] `python3 scripts/verify_pages_site.py`: **PASS**（3 HTML files, 4 JS files, 10 required assets, playground manifest verified）
- [x] `make test_playground_site_e2e`: **PASS**（全 4 グループ、負例 8 件、`node --check` 4/4、DOM ID パリティ `90/90`、#1224 回帰チェック、HTTP 200 × 17 パス）
- [x] `node --check site/app.js && node --input-type=module --check < site/playground.js && node --input-type=module --check < site/playground-worker.js && bash -n scripts/build_playground_assets.sh`: **PASS**
- [x] `formatBytes` / `formatImports` Node.js 単体検証（JA/EN・エッジケース）: **PASS**
- [x] `python3 scripts/verify_public_claims.py --check`: **PASS**（`bin/proteus-boot` SHA-256 `399234cbda23...` 不変）
- [x] `site/styles.css` 波括弧均衡チェック: **PASS**（`244 == 244`）
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability && bash .githooks/pre-commit`: **PASS**（552 file(s), 27 tests, 195 `.sld`, 84 `.scm`, residual `ulisp` 0 件）
