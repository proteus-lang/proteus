---
ID: 1192
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-22
ブランチ: feat/1192-expand-playground-content-tower-collapse-bench-tour-and-share
---

# [FEAT/ENH] Browser Playground Phase 2: コンテンツ拡充（二村射影 Tower Collapse 対決ベンチマーク・3 分体験ガイド・URL ハッシュ共有・Scheme ギャラリー＆CLI 再現連携） (ID: 1192)

## 1. 概要 / Summary

[Issue #1191](1191-enhance-playground-uiux-bilingual-editor-and-inspector.md) で構築した UI/UX 基盤の上に、Proteus の差分価値をブラウザ上で直接体感できる Phase 2 コンテンツ拡充を完了した。**Zero-CDN・厳格 CSP（`script-src 'self' 'wasm-unsafe-eval'` / `worker-src 'self'` / `style-src 'self'`）**を維持したまま全 5 機能を実装した。

1. **二村射影（Tower Collapse）対決ベンチマーク**: Web Worker 上で同一 `mini_rules` 規則を汎用評価器 `rules_eval.wasm`（`31,242 B`）と Direct Cogen 特化 `mini_rules.wasm`（`4,385 B`）で反復実行し、判定一致・バイナリサイズ比（**7.1× 小型化**）・実測速度倍率（Node.js 実測 2,000 回: `1.21 ms` vs `24.07 ms` = **19.9× 高速化**）を `<progress>` バーで可視化。
2. **3 分体験ガイド（「Try Next」4 ステップ）**: 折りたたみ `<details>` で (1) 高階 Scheme 実行 → (2) Fuel / Timeout 隔離 → (3) 二村射影 対決ベンチ → (4) 0-import C ABI 検査、を案内（進捗はセッション内メモリのみ）。
3. **サーバー不要 URL ハッシュ共有（`#pg=...`）**: UTF-8 安全 Base64URL JSON フラグメントでプリセット・ソース・入力・Fuel を往復復元（CWE-20/400 バリデーション＆Fuel `[1, 100000]` クランプ）。
4. **Scheme サンプルギャラリー拡充 ＆ `scheme_eval.wasm` 強化**: `scripts/playground_scheme_eval.scm` に `length`, `append`, `reverse`, `map`, `filter`, `fold-left`, `abs`, `even?`, `odd?` を追加・再ビルド（`102,897 B`）。`map/filter/fold-left`・`Quicksort`・`tak(7,4,2)` スニペットを追加（初期案 `tak(12,6,0)` は 2 MB バンプ専用ヒープの上限に達するため、確実に動作する `tak(7,4,2)` へ調整）。
5. **ローカル CLI 再現連携パネル**: 各プリセットの `cliCommands`（`proteus build` / `proteus cogen` / `proteus export` / `proteus guide`）をコピーボタン付きで表示。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 先行・後続 Issue:
  - [#1189 (`proteus-lang.org` 組み込み用 1 ページ・ブラウザ Playground UI 構築)](1189-build-browser-playground-for-proteus-lang-org-site.md)（Closed）
  - [#1191 (Browser Playground Phase 1: UI/UX 刷新)](1191-enhance-playground-uiux-bilingual-editor-and-inspector.md)（Closed）
  - [#1193 (Wasm 化 Stage 1: C99 バックエンド `--target=wasm-via-c` 拡張)](1193-extend-c99-wasm-via-c-gc-host-osal-and-hexp.md)（Closed。続けて [#1194](1194-build-real-proteus-vm-wasm-via-c-and-integrate-playground.md)［Closed］・[#1195](1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)［Closed］・[#1196](1196-extend-native-wasm32-backend-gc-runtime-and-zero-toolchain-vm.md)［Closed］）

---

## 3. セキュリティ要件・静的検証制約 / Security & Threat Model

- **CWE-79**: `#pg=...` 復元値は `.value` / `textContent` のみ。比較バーはネイティブ `<progress>` を CSS 装飾しインライン `style` ゼロ。
- **CWE-20**: `v === 1` スキーマ・プリセット ID ホワイトリスト・不正 Base64URL/UTF-8/JSON 安全破棄・長さ上限（hash `<= 16,384` / source `<= 8,192` / input `<= 1,024`）。
- **CWE-400**: URL ハッシュ読込時 Fuel クランプ `[1, 100000]`（`fuel=0` 自動実行を防止）、ベンチマーク反復回数クランプ `[100, 20000]`＋Worker タイムアウト強制終了＆再生成。
- **静的制約**: `localStorage` 不使用、`lint_sexpr` / `verify_zero_gauche` / `verify_pages_site.py` 全 PASS。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files

- [x] [scripts/playground_scheme_eval.scm](../../../../scripts/playground_scheme_eval.scm)
- [x] [scripts/playground_rules_eval.scm](../../../../scripts/playground_rules_eval.scm)
- [x] [scripts/build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)
- [x] [site/playground-assets/manifest.json](../../../../site/playground-assets/manifest.json)
- [x] [site/playground-worker.js](../../../../site/playground-worker.js)
- [x] [site/playground.html](../../../../site/playground.html)
- [x] [site/playground.js](../../../../site/playground.js)
- [x] [site/styles.css](../../../../site/styles.css)
- [x] [tests/backend/test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)

---

## 5. 実装内容 / Implementation Summary

Target Branch: `feat/1192-expand-playground-content-tower-collapse-bench-tour-and-share`

1. `scripts/playground_scheme_eval.scm`: `id 28..36`（`length`, `append`, `reverse`, `map`, `filter`, `fold-left`, `abs`, `even?`, `odd?`）を追加（Fuel 計測・エラー伝播対応、`lint_sexpr` 準拠）。
2. `scripts/playground_rules_eval.scm`: 任意の先頭行 `#!bench=<N>`（`1..20000`、省略時 `1` で後方互換）による純粋 Wasm 反復評価ループを追加。
3. `scripts/build_playground_assets.sh`: 再ビルド実施（`scheme_eval.wasm` `102,897 B`, `rules_eval.wasm` `31,242 B`, `mini_rules.wasm` `4,385 B`, `discount_rules.wasm` `5,861 B`）および `manifest.json` へ `cliCommands` 追加、`descEn`/`descJa` を実測サイズ `31,242 B` へ更新。
4. `site/playground-worker.js`: `type: "benchmark"` ハンドラを追加（`mini_rules.wasm` vs `rules_eval.wasm` の判定一致・サイズ比・速度倍率を返却）。
5. `site/playground.html` / `site/playground.js` / `site/styles.css`: `#pg-share`、`<details id="pg-tour">`（4 ステップ）、`#pg-share-notice`、`#pg-bench-card`（`<progress>` 比較バー）、`<details id="pg-cli-panel">`、`I18N` 拡張、`hof`/`qsort`/`tak(7,4,2)` スニペット、UTF-8 安全 Base64URL 共有＆クランプを実装。
6. `tests/backend/test_playground_site_e2e.sh`: `cliCommands`、DOM ID 整合（`86/86`）、新プリミティブ群（`hof=220`, `qsort=8`, `tak(7,4,2)=4`, `abs`/`reverse`/`odd?`）、`#!bench=200` 判定一致、URL ハッシュ往復＆CWE-20/400 負例検証を追加。

---

## 6. 完了条件 / Success Criteria (DoD)

### 機能要件
- [x] `mini_rules` 選択時に Tower Collapse 対決ベンチマーク（`rules_eval.wasm` vs `mini_rules.wasm`）が実行され、判定一致・サイズ比・速度倍率が `<progress>` バー付きで表示されること。
- [x] 3 分体験ガイド（4 ステップ）がプリセット／スニペット切替・実行と連動し、セッション内の進捗（`X/4`）が更新されること。
- [x] `#pg=...` URL ハッシュ共有が往復復元でき、不正入力・サイズ超過・`fuel=0` が安全に処理／クランプされること。
- [x] 再ビルドされた `scheme_eval.wasm` 上で新プリミティブ群および `Quicksort` / `tak(7,4,2)` サンプルが動作すること。
- [x] プリセット連動のローカル CLI 再現パネルがコピー可能で、全 Phase 2 文言が `EN / 日本語` トグルに追従すること。

### 品質・セキュリティゲート（実測結果）
- [x] `python3 scripts/verify_pages_site.py`: **PASS**（3 HTML, 4 JS, 10 required assets, manifest verified）
- [x] `python3 scripts/verify_public_claims.py --check`: **PASS**（`bin/proteus-boot` SHA-256 `f9c7943a5b33...` 不変）
- [x] `make test_playground_site_e2e`: **PASS**（全 4 グループ、DOM ID `86/86`、負例 7 件、新プリミティブ、`#!bench=200` 一致、URL ハッシュ往復＆CWE-20/400、HTTP 200 × 14 パス）
- [x] Node.js ライブベンチ実測（2,000 回）: `mini_rules.wasm` `1.21 ms` (`4,385 B`) vs `rules_eval.wasm` `24.07 ms` (`31,242 B`) — **7.1× 小型化 / 19.9× 高速化 / verdict=2 一致**
- [x] `make test_wasm_js_e2e test_wasm_native_e2e`: **PASS**（4/4, 3/3）
- [x] `site/styles.css` 波括弧均衡: **PASS**（`238 == 238`）
- [x] `make verify_zero_gauche lint_sexpr test_lint_sexpr test_r7rs_traceability && bash .githooks/pre-commit`: **PASS**（540 file(s), 27 tests, 168 `.sld`, 67 `.scm`）
- [x] 相対リンク実在・絶対ファイルシステムパス不在チェック: **PASS**
