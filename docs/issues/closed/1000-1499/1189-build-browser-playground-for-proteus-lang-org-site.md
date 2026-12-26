---
ID: 1189
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-22
---

# [FEAT/ENH] `proteus-lang.org` 組み込み用 1 ページ・ブラウザ Playground UI（Scheme / PEG DSL 即時実行 ＆ WAT/IR プレビュー）構築 (ID: 1189)

## 1. 概要 / Summary

外部エンジニアが URL を開いた瞬間に「インストール不要・ブラウザ上で即座に動かせる体験」を提供するため、[Issue #1188](1188-implement-wasm-js-host-abstraction-and-wat-preview-backend.md) の `--target=wasm-js`・`--emit-wat`・`proteus-wasm-host.js` を基盤とした `proteus-lang.org`（`site/`）組み込み用の 1 ページ完結ブラウザ Playground（[site/playground.html](../../../../site/playground.html)）を構築した。

ユーザーは CDN・外部サーバ・インストール一切なしで、(1) 基本 Scheme 計算（`(+ 1 1)`, `fib(10)`, Fuel/Timeout ガード）、(2) PEG + `mini_rules` DSL（正規表現の二村射影特化 `mini_rules.wasm` ＋編集時リアルタイム評価 `rules_eval.wasm`）、(3) 0-import 輸出＆境界検査（`discount_rules.wasm`）を Web Worker 隔離環境上で実行し、`WAT` / `LIR & Residual` / `Wasm Info` プレビューを 1 画面で確認できる。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../../../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../../../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../../../designs/DSN-33-22-proteus_language_workbench_interpreter_generator_and_guest_runtime_architecture.md)
- 前提・先行 Issue（Closed）:
  - [#1188 (LIR → Wasm32 ホスト抽象化 `--target=wasm-js` ＆ WAT プレビュー出力)](1188-implement-wasm-js-host-abstraction-and-wat-preview-backend.md)
  - [#1136 (`README.md`・`site/index.html` 刷新 ＆ `VERIFIED_MANIFEST.md`)](1136-reposition-readme-site-as-verified-language-workbench-and-sync-hashes.md)
  - [#1141 (ネイティブ Wasm32 バックエンド ＆ 組み込み DSL パッケージ)](1141-implement-native-wasm32-backend-and-embedded-dsl-package.md)

---

## 3. 成果物 / Deliverables

### 新設ファイル
- [x] [site/playground.html](../../../../site/playground.html)（1 ページ Playground UI 本体、厳格 CSP・`worker-src 'self'`・日英/テーマ切替対応）
- [x] [site/playground.js](../../../../site/playground.js)（UI 制御・プリセット管理・Worker タイムアウト強制終了＆自動再生成・`textContent`/`createElement` のみ）
- [x] [site/playground-worker.js](../../../../site/playground-worker.js)（Web Worker 分離実行＆ Stage 2 差し替え可能メッセージ契約）
- [x] [site/proteus-wasm-host.js](../../../../site/proteus-wasm-host.js)（[examples/export/wasm/proteus-wasm-host.js](../../../../examples/export/wasm/proteus-wasm-host.js) とバイト完全一致同期）
- [x] `site/playground-assets/`（`manifest.json`・`scheme_eval.{wasm,wat,lir.txt}` 91,019 B・`rules_eval.{wasm,wat}`・`mini_rules.{wasm,wat,peg}` 4,385 B・`mini_rules_residual.scm`・`sample.rules`・`discount_rules.{wasm,wat,lir.txt}` 5,861 B）
- [x] [scripts/playground_scheme_eval.scm](../../../../scripts/playground_scheme_eval.scm)（スタンドアロン Wasm32 ミニ Scheme 評価器、`#!fuel=<N>` 対応）
- [x] [scripts/playground_rules_eval.scm](../../../../scripts/playground_rules_eval.scm)（スタンドアロン Wasm32 `mini_rules` PEG DSL 評価器）
- [x] [scripts/build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)（決定論的アセットビルド＆`manifest.json` 生成）
- [x] [tests/backend/test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)（全 4 グループ E2E テスト）

### 変更ファイル
- [x] [site/index.html](../../../../site/index.html)（ナビ＆ヒーロー CTA へ `./playground.html` 導線を追加。`bin/proteus-boot` SHA-256 維持）
- [x] [site/styles.css](../../../../site/styles.css)（Playground 2 ペイン／タブ UI・ダーク/ライト両テーマ・レスポンシブスタイル追記）
- [x] [scripts/verify_pages_site.py](../../../../scripts/verify_pages_site.py)（CSP ディレクティブ＆空白トークン厳密一致化・`'wasm-unsafe-eval'` 許可＆`'unsafe-eval'`/`'unsafe-inline'` 拒否・`worker-src 'self'` 必須・`site/*.js` 全走査・`manifest.json` CWE-22 検査・`--site-dir` 追加）
- [x] [examples/export/wasm/proteus-wasm-host.js](../../../../examples/export/wasm/proteus-wasm-host.js)（ヘッダコメント内の禁止語句誤検知表現を整理し `site/proteus-wasm-host.js` と同期）
- [x] [mk/test_compiler.mk](../../../../mk/test_compiler.mk), [Makefile](../../../../Makefile)（`lint_sexpr` へ新 `.scm` 2 本登録、`test_playground_site_e2e` ターゲット登録）

---

## 4. 検証結果 / Verification Results

実施ブランチ: `feat/1189-build-browser-playground-for-proteus-lang-org-site`

| 検証項目 | 結果 |
| :--- | :--- |
| `python3 scripts/verify_pages_site.py` | PASS（3 HTML, 4 JS, 10 required assets, playground manifest） |
| `make verify_public_claims` | PASS（`bin/proteus-boot` SHA-256=`f9c7943a5b33...`, `10,160,168 B`） |
| `make test_playground_site_e2e` | PASS（all 4 groups: manifest 整合、CSP 正例＋負例 5 件［`'unsafe-eval'`, `'unsafe-inline'`, `worker-src` 欠落, `innerHTML`×2］、Node Wasm 4 モジュール実行、HTTP 200×13 URL） |
| `make verify_zero_gauche` | PASS |
| `make lint_sexpr` | PASS（540 files balanced） |
| `make test_lint_sexpr` | PASS（27/27） |
| `make test_r7rs_traceability` | PASS（168 `.sld`, 67 `lib/core/*.scm`） |
| `make test_wasm_js_e2e` | PASS（all 4 groups） |
| `make test_wasm_native_e2e` | PASS（all 3 groups, 0-import 互換） |
| `bash .githooks/pre-commit` | PASS |
| CSS ブレース整合検査 | PASS（172 `{` == 172 `}`） |

---

## 5. 完了条件 / Success Criteria (DoD)

- [x] `site/playground.html` を静的 HTTP サーバで開いた際、外部ツール・インストール・CDN 依存一切なしで、① `(+ 1 1)` / `fib(10)` 等の基本 Scheme 計算、② PEG/`mini_rules` DSL サンプル（特化＆編集評価）、③ `discount_rules`（0-import 境界検査）、④ 生成コード（`WAT` / `LIR & Residual` / `Wasm Info`）プレビューが動作すること。
- [x] 無限ループ入力時に Fuel ガードまたはタイムアウト（`worker.terminate()`＋自動再生成）で UI がフリーズせず再実行可能であること。
- [x] `python3 scripts/verify_pages_site.py` が新規 HTML / JS / Worker / Wasm アセットを含め 100% PASS し、負例テスト（`'unsafe-eval'` / `'unsafe-inline'` / `worker-src` 欠落 / `innerHTML`）が `tests/backend/test_playground_site_e2e.sh` で確認されること。
- [x] [site/index.html](../../../../site/index.html) から `./playground.html` への導線が機能し、ダーク／ライトおよび日英切替が崩れないこと。
- [x] 必須品質ゲート一式（`verify_pages_site.py`, `verify_public_claims`, `test_playground_site_e2e`, `verify_zero_gauche`, `lint_sexpr`, `test_lint_sexpr`, `test_r7rs_traceability`, `test_wasm_js_e2e`, `test_wasm_native_e2e`, `pre-commit`）がすべて PASS すること。
