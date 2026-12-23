---
ID: 1224
種別: Feature
優先度: High
ステータス: Open (In Progress)
ブランチ: feat/1224-playground-ui-bugfixes-dynamic-sizes-and-general-terminology
---

# [FEAT/ENH] Browser Playground UI/UX 改善 Phase 1: 既存 UI バグ修正・Wasm サイズ表記の動的同期・専門用語の一般化（日英） (ID: 1224)

## 1. 概要 / Summary
`site/playground.html`（`https://proteus-lang.org/playground.html`）における既存の UI・データ不整合バグ 4 点を修正し、初見ユーザー向けに専門用語・内部ターゲット名・不自然な直訳表現を日英双方で一般用語ベースへ統一する。

### 既存 UI・データ不整合バグ修正（4 点）
1. **プレビュータブの CSS クラス名不一致**: `site/playground.html`（L257–260）が `class="tab-btn"` を指定している一方、`site/styles.css` には `.tab-button` のみが定義されており、タブが素のブラウザボタンとして表示されている。
2. **ハードコードされた古い Wasm バイト数表記**: `site/playground.js`（L133–134）・`site/playground-assets/manifest.json`（L40–41）・`scripts/build_playground_assets.sh`（L368–369）に古い値 `4,385 B` / `31,242 B` が直書きされており、実際の `manifest.json` 計測値（`6,684 B` / `85,219 B`）と矛盾している。`manifest.json` からの動的参照・フォーマットへ統一し、KB/MB 併記でサイズ感を直感化する。
3. **未定義 CSS 変数 `var(--bg-soft)` の参照**: `site/styles.css`（L1509）の `.pg-fallback-wrap` が未定義の `--bg-soft` を参照している。
4. **エディタ行折り返し時のガターズレ**: `.pg-textarea` に `white-space: pre; overflow-x: auto;` が未指定のため、長い行が折り返されると左側の行番号ガター（`#pg-gutter`）と行がズレる。

### 専門用語の一般化（日英）
- **プリセット名**:
  - `proteus-vm (R7RS)` → `Scheme 実行環境 (R7RS 準拠 VM)` / `Scheme (R7RS VM)`
  - `PEG + mini_rules DSL` → `独自ルール言語の高速化 (PEG → Wasm)` / `Custom Rule DSL (PEG → Wasm)`
  - `輸出 & 境界検査 (0-import)` → `独立 Wasm ライブラリ & 安全性テスト` / `Standalone Wasm Library & Safety Checks`（「輸出」の不自然な直訳を解消）
- **ツールバー・バッジ**:
  - `実行` / `Wasm へコンパイル` → `即時実行` / `Wasm にコンパイル`（役割差を明確化）
  - `Fuel` → `最大ステップ数 (Fuel)` / `Step Limit (Fuel)`
  - `— imports` → `外部依存: N 件`（0 件時は `外部依存ゼロ (0)` / `0 imports (standalone)`）
- **パイプライン・タブ・エンジンピル・ベンチマーク・スニペット・入力ラベル**:
  - パイプライン 2〜4 を `2. 中間表現・最適化 (LIR)` / `3. 生成 Wasm (WAT)` / `4. C/JS 連携・安全性` へ一般化
  - `proteus-vm.wasm (:wasm-js)` 等の内部ターゲット名を一般向けモード表記へ整理
  - `二村射影` / `Tower Collapse` は見出しでは一般表現（`ルール専用 Wasm（事前特化）` / `汎用評価器 vs ルール専用 Wasm 速度比較（二村射影）`）を主とし、カッコ・解説内で補足
  - `tak(12,6,0) GC`・`数値タワー`・`guard / values`・`syntax-rules`・`define-library`・`生入力` を分かりやすい日英表現へ整理

---

## 2. トレーサビリティ / Traceability
- 関連要求・設計仕様:
  - [REQ-01 (システム要求事項定義書)](../requirements/REQ-01-system_requirements.md)
  - [DSN-33-14 (外部エコシステム向け摩擦ゼロ FFI / C99 / Wasm 輸出工場)](../designs/DSN-33-14-proteus_zero_friction_ffi_and_wasm_export_factory_architecture.md)
  - [DSN-33-25 (検証付きメタコンパイラ＆言語ワークベンチ統合設計書)](../designs/DSN-33-25-proteus_verified_language_workbench_and_ai_agent_platform_architecture.md)
- 先行・後続 Issue:
  - [#1191 (Browser Playground Phase 1: UI/UX 刷新)](closed/1000-1499/1191-enhance-playground-uiux-bilingual-editor-and-inspector.md)（Closed）
  - [#1192 (Browser Playground Phase 2: コンテンツ拡充)](closed/1000-1499/1192-expand-playground-content-tower-collapse-bench-tour-and-share.md)（Closed）
  - [#1195 (proteus-compiler.wasm ＆ ライブコンパイル統合)](closed/1000-1499/1195-build-proteus-compiler-wasm-and-enable-live-playground-compile.md)（Closed）
  - [#1196 (ネイティブ Wasm32 バックエンド拡張)](closed/1000-1499/1196-extend-native-wasm32-backend-gc-runtime-and-zero-toolchain-vm.md)（Closed）
  - [#1225 (Browser Playground UI/UX 改善 Phase 2: Tip/Hint・解説・用語集・Tour)](1225-playground-tips-hints-contextual-guides-glossary-and-tour.md)（後続）
  - [#1226 (Browser Playground UI/UX 改善 Phase 3: レイアウト・進捗・修復・a11y)](1226-playground-layout-progress-cancel-error-recovery-and-a11y.md)（後続）

---

## 3. セキュリティ要件・静的検証制約 / Security & Threat Model
- **CWE-79 (DOM XSS)**: すべてのローカライズ済みラベル・バイトサイズ・依存数バッジは `textContent` のみで更新し、`.innerHTML`・インライン `style`・インライン `on*` イベントハンドラを使用しない。
- **厳格 CSP ＆ Zero-CDN**: `site/playground.html` の CSP（`default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self'; style-src 'self'; ...`）を変更せず維持する。`localStorage` 不使用。
- **CWE-20 (入力・数値フォーマット検証)**: `formatBytes(bytes)` / `formatImports(count)` は非有限値・負数入力時に安全なフォールバック表記（`— B` / `— imports`）を返す。
- **アセット整合性**: `manifest.json` のメタデータ更新（`titleEn`/`titleJa`/`descEn`/`descJa`）は `wasmBytes` / `runnerWasmBytes` / `watLines` / `imports` を改変せず、`verify_pages_site.py` および `test_playground_site_e2e.sh` のサイズ一致検証を壊さないこと。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [playground.html](../../site/playground.html)
- [ ] [playground.js](../../site/playground.js)
- [ ] [styles.css](../../site/styles.css)
- [ ] [manifest.json](../../site/playground-assets/manifest.json)
- [ ] [build_playground_assets.sh](../../scripts/build_playground_assets.sh)
- [ ] [test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)
- [ ] [verify_pages_site.py](../../scripts/verify_pages_site.py)

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1224-playground-ui-bugfixes-dynamic-sizes-and-general-terminology`

1. **`site/playground.html` のタブクラス修正・静的ラベル一般化**
   - L257–260: `#pg-tab-wat`, `#pg-tab-lir`, `#pg-tab-abi`, `#pg-tab-info` の `class="tab-btn"` を `class="tab-button"` へ修正し、`data-en` / `data-ja` を付与（`WAT`、`LIR / Specialized` vs `LIR / 最適化コード`、`C / JS Host` vs `C / JS 呼び出し`、`Wasm Summary` vs `Wasm 概要`）。
   - `#pg-pipeline` の `data-en` / `data-ja` を更新（`1. Source` / `1. ソース`、`2. Intermediate / Specialized (LIR)` / `2. 中間表現・最適化 (LIR)`、`3. Generated Wasm (WAT)` / `3. 生成 Wasm (WAT)`、`4. C / JS Integration & Safety` / `4. C/JS 連携・安全性`）。
   - `#pg-run`（`Run` / `即時実行`）、`#pg-compile`（`Compile → Wasm` / `Wasm にコンパイル`）、`Fuel` ラベル（`Step Limit (Fuel)` / `最大ステップ数 (Fuel)`）、`Timeout (ms)` ラベル（`Timeout (ms)` / `タイムアウト (ms)`）、`#pg-input-label`（`Arguments (Raw)` / `引数テキスト（直接編集）`）を更新。
2. **`site/styles.css` の未定義変数修正・エディタ折り返し抑止**
   - L1509 `.pg-fallback-wrap`: 未定義 `background: var(--bg-soft);` を `background: var(--bg-elevated);` へ置換。
   - `.pg-textarea`: `white-space: pre; overflow-x: auto; tab-size: 2;` を追加し、`.pg-gutter` の `font-size: 0.88rem; line-height: 1.55; padding: 12px 10px;` と完全一致させる。
   - `.pg-tabs .tab-button` が `.pg-card` 内・ライト/ダーク両テーマ・モバイル幅（`<= 640px`）で崩れないことを確認・微調整。
3. **`scripts/build_playground_assets.sh` & `site/playground-assets/manifest.json` の動的サイズ化・用語更新**
   - `build_playground_assets.sh` 内の `mini_rules` `descEn` / `descJa` で直書きされている `4,385 B` / `31,242 B` を、`f"{(out / 'mini_rules.wasm').stat().st_size:,} B"` および `f"{(out / 'rules_eval.wasm').stat().st_size:,} B"` による動的生成へ置換。
   - プリセット `titleJa` / `titleEn`・`descJa` / `descEn` を一般用語化（`discount` から `"輸出"` を除去）し、`site/playground-assets/manifest.json` を同内容で同期（既存の `wasmBytes`・`runnerWasmBytes`・`watLines`・`imports` は保持）。
     - `scheme`: `titleJa: "Scheme 実行環境 (R7RS 準拠 VM)"` / `titleEn: "Scheme (R7RS VM)"`
     - `mini_rules`: `titleJa: "独自ルール言語の高速化 (PEG → Wasm)"` / `titleEn: "Custom Rule DSL (PEG → Wasm)"`
     - `discount`: `titleJa: "独立 Wasm ライブラリ & 安全性テスト"` / `titleEn: "Standalone Wasm Library & Safety Checks"`
4. **`site/playground.js` の動的サイズ・依存数フォーマットと I18N 用語更新**
   - `formatBytes(bytes)`（`< 1024` → `${n} B`、`< 1048576` → `${(n / 1024).toFixed(1)} KB (${n.toLocaleString()} B)`、それ以上 → `${(n / 1048576).toFixed(2)} MB (${n.toLocaleString()} B)`）および `formatImports(count)`（JA: `0` → `外部依存ゼロ (0)`、他 → `外部依存: ${n} 件` / EN: `0` → `0 imports (standalone)`、他 → `${n} imports`）を実装。
   - モジュール状態 `lastWasmBytes` / `lastImportCount` を保持し、`renderLocalizedUI()` 実行時にも `#pg-badge-bytes` / `#pg-badge-imports` を再描画して日英切替に即時追従させる。
   - `I18N.{ja,en}.engineLabels` のハードコード `4,385 B` / `31,242 B` を撤廃し、`setEnginePill(kind)` 内で `manifest.presets` の `mini_rules.wasmBytes` / `mini_rules.runnerWasmBytes` から動的に文字列を組み立てる。
   - `I18N.{ja,en}` の `engineLabels`・`compileBtn`・`restoreCanonical`・`rawInputRules`・`rawInputDiscount`・`benchTitle`（`汎用評価器 vs ルール専用 Wasm 速度比較（二村射影）` / `Generic Evaluator vs Specialized Wasm Benchmark`）・`benchHint`・`tourSteps`・スニペット名（`tak(12,6,0) GC` → `竹内関数 (再帰・GC負荷)`、`数値タワー (50!・有理数)` → `多倍長整数・分数 (50!)`、`guard / values` → `例外処理と多値 (guard/values)`、`syntax-rules` → `衛生的マクロ (syntax-rules)`、`define-library` → `モジュール定義 (define-library)`）を一般化する。
5. **`tests/backend/test_playground_site_e2e.sh` への回帰検証追加**
   - `site/playground.html` に `tab-btn` が 0 件であり、プレビュータブ 4 件が `tab-button` であることを検証。
   - `site/styles.css` に `--bg-soft` が 0 件であり、波括弧が均衡していることを検証。
   - `site/playground.js` および `site/playground-assets/manifest.json` に古い直書き `4,385` / `31,242` が 0 件であること、かつ `manifest.json` の `mini_rules` 説明文に実際の `wasmBytes` / `runnerWasmBytes` が含まれることを検証。
   - `manifest.json`・`playground.html`・`playground.js` に `"輸出"` が含まれないことを検証。

---

## 6. 完了条件 / Success Criteria (DoD)

### 機能要件
- [ ] プレビュータブ 4 個（`WAT` / `LIR` / `C/JS` / `Wasm 概要`）に `.tab-button` スタイルが正しく適用され、ライト/ダーク両テーマおよびモバイル幅で視認・操作できること
- [ ] `manifest.json`・`build_playground_assets.sh`・`playground.js` の Wasm サイズ表記に古い直書き値（`4,385` / `31,242`）が残っておらず、実測サイズと完全に同期して KB/MB 併記されること
- [ ] `.pg-fallback-wrap` が定義済み CSS 変数 `var(--bg-elevated)` を参照し、`--bg-soft` が 0 件であること
- [ ] 長い行を含むソースコードでも `.pg-textarea` が折り返されず、`#pg-gutter` の行番号と行位置が常に一致すること
- [ ] 日英（`EN / 日本語`）トグル切替時にプリセット名・エンジンピル・バッジ（サイズ・外部依存数）・パイプライン・タブ・ベンチマーク見出し・スニペット名がすべて一般用語で即時更新されること

### 品質・セキュリティゲート
- [ ] `python3 scripts/verify_pages_site.py`: PASS（厳格 CSP・インライン style/script ゼロ・`innerHTML`/`localStorage` ゼロ）
- [ ] `make test_playground_site_e2e`: PASS（新規追加の回帰チェック・DOM ID パリティ・HTTP 200 を含む全 4 グループ）
- [ ] `node --input-type=module --check < site/playground.js`: PASS
- [ ] `bash -n scripts/build_playground_assets.sh`: PASS
- [ ] `site/styles.css` 波括弧均衡チェック: PASS
- [ ] `make verify_zero_gauche lint_sexpr test_lint_sexpr && bash .githooks/pre-commit`: PASS
