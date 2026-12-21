---
ID: 1189
種別: Feature
優先度: High
ステータス: Open (In Progress)
---

# [FEAT/ENH] `proteus-lang.org` 組み込み用 1 ページ・ブラウザ Playground UI（Scheme / PEG DSL 即時実行 ＆ WAT/IR プレビュー）構築 (ID: 1189)

## 1. 概要 / Summary

外部エンジニアが URL を開いた瞬間に「インストール不要・ブラウザ上で即座に動かせる体験」を提供し、初期離脱ポイントを解消するため、[Issue #1188](1188-implement-wasm-js-host-abstraction-and-wat-preview-backend.md) の `--target=wasm-js` および `proteus-wasm-host.js` を基盤とした `proteus-lang.org`（`site/`）組み込み用の 1 ページ完結ブラウザ Playground（`site/playground.html`）を構築する。

ユーザーはブラウザ上で、(1) 基本 Scheme 計算（`(+ 1 1)`, 条件分岐、ローカル変数、再帰 `fib` 等）および (2) 小さな PEG 文法＋評価器（`mini_rules` 等）のサンプルを編集・実行し、出力結果と生成コード（WAT / Wasm セクションサイズ・Import 一覧・残余コード／LIR プレビュー）を 1 画面で即座に体感できる。

---

## 2. トレーサビリティ / Traceability

- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
- 前提・先行 Issue:
  - [#1188 (LIR → Wasm32 ホスト抽象化 `--target=wasm-js` ＆ WAT プレビュー出力)](1188-implement-wasm-js-host-abstraction-and-wat-preview-backend.md)（Open / 先行実装必須）
  - [#1136 (`README.md`・`site/index.html` 刷新 ＆ `VERIFIED_MANIFEST.md`)](closed/1000-1499/1136-reposition-readme-site-as-verified-language-workbench-and-sync-hashes.md)（Closed）
  - [#1141 (ネイティブ Wasm32 バックエンド ＆ 組み込み DSL パッケージ)](closed/1000-1499/1141-implement-native-wasm32-backend-and-embedded-dsl-package.md)（Closed）

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 新設予定ファイル
- [ ] `site/playground.html`（新設：1 ページ Playground UI 本体、厳格 CSP・日英/テーマ切替対応）
- [ ] `site/playground.js`（新設：UI 制御・プリセット管理・Worker ライフサイクル・タイムアウト強制終了）
- [ ] `site/playground-worker.js`（新設：Web Worker による Wasm 分離実行＆メッセージプロトコル）
- [ ] `site/proteus-wasm-host.js`（新設：[Issue #1188](1188-implement-wasm-js-host-abstraction-and-wat-preview-backend.md) の `examples/export/wasm/proteus-wasm-host.js` を同梱・同期）
- [ ] `site/playground-assets/`（新設：決定論的ビルドスクリプトで生成・配置する `.wasm` / `.wat` / Residual・LIR プレビュー資産）
- [ ] `scripts/build_playground_assets.sh`（新設：`proteus` で `.wasm` / `.wat` / IR プレビューおよびホストシムを `site/playground-assets/` へ生成・同期）
- [ ] `tests/backend/test_playground_site_e2e.sh`（新設：静的検証・`'unsafe-eval'` 拒否 vs `'wasm-unsafe-eval'` 許可テスト・アセット整合性検証）

### 変更対象ファイル
- [ ] [site/index.html](../../site/index.html)（ナビゲーションおよびヒーロー CTA に `./playground.html` への「Try Playground」導線を追加）
- [ ] [site/styles.css](../../site/styles.css)（Playground 2 ペイン／タブ UI・ダーク/ライト両テーマ・レスポンシブスタイル追記）
- [ ] [scripts/verify_pages_site.py](../../scripts/verify_pages_site.py)（CSP トークン判定改修・`worker-src 'self'` 検証・`site/*.js` 全ファイル走査化）
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk), [Makefile](../../Makefile)（`test_playground_site_e2e` ターゲット登録）

---

## 4. 実装方針 / Implementation Plan

Target Branch: `feat/1189-build-browser-playground-for-proteus-lang-org-site`

> **セキュリティ最優先制約**: GitHub Pages 静的配信環境における [verify_pages_site.py](../../scripts/verify_pages_site.py) の規約を厳守する。インライン `<script>`・`<style>`・`on*` 属性・`innerHTML`・`eval`・`new Function`・`localStorage`・`console.log`・外部 CDN 参照・ルート相対 URL（`/` 始まり）を一切使用しない。

### 4.1 2 段階実行アーキテクチャ（GitHub Pages 完全静的・サーバーレス）

1. **Stage 1（本 Issue の完了範囲・即時公開可能）**:
   - `scripts/build_playground_assets.sh` により、Proteus 自身で `--target=wasm-js` 出力した軽量 Wasm モジュール群と `manifest.json`（プリセット一覧・`.wasm` バイトサイズ・`.wat` / `.lir.txt` / `.residual.scm` の相対パスを記述）を `site/playground-assets/` へ決定論的に配置する：
     - **Preset 1（Basic Scheme）**: `(+ 1 1)`, 条件分岐, `let`, 再帰 `fact` / `fib` 等を評価するミニ Scheme 評価器 `.wasm` + `.wat` + LIR スナップショット。
     - **Preset 2（PEG + Rules DSL）**: `mini_rules`（PEG 文法定義＋ルール評価器＋サンプル入力）の `.wasm` + `.wat` + Residual Scheme / LIR スナップショット。
     - **Preset 3（Export / Bounds Demo）**: `discount_rules`（スカラー・バイトスライス・Fuel/NULL 境界安全チェック）の `.wasm` + `.wat` + Import 0 件検証プレビュー。
   - ユーザーがテキストエリア上でソース式／入力を自由に書き換えて `Run` を押すと、Web Worker 上の Wasm インスタンスへ渡して即時評価し、戻り値・標準出力・実行時間・バイナリサイズを表示する。
   - 生成コードプレビュー欄のタブ切替で、**`WAT`**・**`LIR / Residual`**・**`Wasm Modules & Imports`**（サイズ・セクション内訳・Import 一覧）を確認可能にする。
2. **Stage 2（次期拡張フック確保・Worker メッセージ契約）**:
   - `site/playground-worker.js` の JSON シリアライズ可能メッセージ契約を以下のように固定し、将来 `proteus-mini-compiler.wasm` によるブラウザ内リアルタイム LIR → Wasm32 コンパイルへ UI 無改修で差し替え可能な構造とする：
     - 要求: `{ id, type: "run" | "compile", preset, source, input, fuelLimit }`
     - 応答: `{ id, ok, stdout, stderr, result, elapsedMs, wasmBytes, imports, error }`

### 4.2 UI/UX 設計（`site/playground.html`, `site/styles.css`, `site/playground.js`）

- 既存 [site/index.html](../../site/index.html) のデザインシステム（ダーク／ライトテーマ切替・日英バイリンガル切替 `data-en` / `data-ja`・キーボード操作対応 `role="tab"`）を完全継承し、ヘッダナビおよびヒーロー CTA ボタンから `./playground.html` へリンク（`data-en="Playground"` / `data-ja="Playground"`）する。
- **レイアウト構成**:
  - トップバー：プリセット選択、`Run` / `Reset` ボタン、実行時間 / Wasm バイト数 / Imports 数 / Fuel 上限バッジ、`index.html` 戻りリンク。
  - 左ペイン：コード入力エリア（Scheme 式 または PEG 文法／ルール＋入力値フィールド）。
  - 右ペイン：上段＝実行結果（`stdout` / 戻り値 / エラーメッセージ）、下段＝タブ切替プレビュー（`WAT` / `LIR & Residual` / `Wasm Info`）。

### 4.3 静的セキュリティ検証 ＆ CSP 改修（`scripts/verify_pages_site.py`）

1. **必須ファイル・CSP `'wasm-unsafe-eval'` 誤検知バグの解消**:
   - `REQUIRED_FILES`（[verify_pages_site.py](../../scripts/verify_pages_site.py) line 15）へ `"playground.html"`, `"playground.js"`, `"playground-worker.js"`, `"proteus-wasm-host.js"` を追加する。
   - 現行 [verify_pages_site.py](../../scripts/verify_pages_site.py)（lines 187–207）は `FORBIDDEN_CSP_TOKENS = ("unsafe-inline", "unsafe-eval")` を部分文字列一致（`if forbidden in csp.lower()`）で判定しているため、WebAssembly 実行に必要な CSP3 標準トークン `'wasm-unsafe-eval'` が `"unsafe-eval"` に部分一致して誤検知 FAIL する。
   - これを **ディレクティブ分割＋空白区切りトークン厳密一致（`token.strip("'") in FORBIDDEN_CSP_TOKENS`）** へ改修し、`'unsafe-eval'`・`'unsafe-inline'` は引き続き厳格拒否しつつ、`'wasm-unsafe-eval'` のみ明示許可（かつ `playground.html` に対して `worker-src 'self'` を必須検証）する。
   - `site/playground.html` の CSP `<meta>` には最小権限ポリシー（`default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self'; style-src 'self'; object-src 'none'; base-uri 'self'; form-action 'none'`）を設定する。
2. **JS 検証対象の全ファイル化**:
   - `verify_js()`（[verify_pages_site.py](../../scripts/verify_pages_site.py) lines 224–235）を単一 `app.js` 固定から `sorted(site_root.glob("*.js"))` 全ファイル走査へ拡張し、`playground.js`・`playground-worker.js`・`proteus-wasm-host.js` の全ファイルについて禁止シンクゼロを機械保証する。

### 4.4 脅威モデルとセキュリティ要件

- **CWE-400（ブラウザフリーズ・無限ループ／メモリ枯渇 DoS）**: すべての Wasm 実行を専用 Web Worker に隔離し、Fuel 上限＋ウォールクロックタイムアウト（既定 2,000 ms）超過時に `worker.terminate()` で強制終了して新規 Worker を安全に再生成・復帰する。
- **CWE-79（XSS）**: すべてのユーザー入力表示・実行出力・WAT/IR プレビュー描画に `textContent` / `createElement` のみを使用し、インライン `<script>` / `<style>` / `on*` 属性ゼロを維持する。
- **CWE-22（パストラバーサル／サブパス逸脱）**: すべてのローカル参照を `./` 相対パスに統一し、GitHub Pages サブパス配信互換を維持する。

---

## 5. 完了条件 / Success Criteria (DoD)

- [ ] `site/playground.html` を静的 HTTP サーバ（`python3 -m http.server` 等）で開いた際、外部ツール・インストール・CDN 依存一切なしで、① `(+ 1 1)` 等の基本 Scheme 計算、② 小さな PEG/ルール DSL サンプル、③ 生成コード（WAT / LIR・Residual / Wasm サイズ＆Import 情報）プレビューが動作すること。
- [ ] 無限ループ入力時にタイムアウトで Web Worker が安全終了し、UI がフリーズせず再実行可能であること。
- [ ] `python3 scripts/verify_pages_site.py` が新規 HTML / JS / Worker / Wasm アセットを含め 100% PASS し、負例テスト（`'unsafe-eval'` 混入の拒否、`'wasm-unsafe-eval'` 単独許可）が `tests/backend/test_playground_site_e2e.sh` で確認されること。
- [ ] [site/index.html](../../site/index.html) から `./playground.html` への導線が機能し、ダーク／ライトおよび日英切替が崩れないこと。
- [ ] 既存のネイティブ（ELF64 / C99）・Wasm バックエンドおよび R7RS テスト（923/923）に一切の回帰がないこと。
- [ ] 以下の必須品質ゲートがすべて PASS すること:
  - [ ] `python3 scripts/verify_pages_site.py`
  - [ ] `make verify_public_claims`
  - [ ] `make test_playground_site_e2e`
  - [ ] `make verify_zero_gauche`
  - [ ] `make lint_sexpr` & `make test_lint_sexpr`
  - [ ] `make test_r7rs_traceability`
  - [ ] `bash .githooks/pre-commit`
