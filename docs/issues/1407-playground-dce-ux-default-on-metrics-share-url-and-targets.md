---
ID: 1407
種別: Feature
優先度: High
ステータス: Open (In Progress)
---

# [FEAT/ENH] Playground Codegen Preview の DCE UX 強化（既定 ON・削減率表示・共有 URL 永続化・文言同期・`discount` / `scheme-lib` 対応） (ID: 1407)

## 1. 概要 / Summary
Playground の Codegen Preview では [playground.html](../../site/playground.html)（L464: `aria-pressed="false"`, `DCE: OFF`）および [playground.js](../../site/playground.js)（L1171: `let codegenDceEnabled = false;`）の初期値が OFF となっているため、初見ユーザーがトグルを押すまで冗長な未最適化コードが表示される。また共有 URL ハッシュ（`encodeShareState` / `decodeShareHash`）に `dce`・`target` 状態が含まれず、英語ツールチップ（`I18N.en.tips.codegenDce`）も `"unused Scheme runtime helpers"` のまま古い。

さらに以下の実装上のギャップが判明している:
- **キャッシュキー不整合バグ**: [playground.js](../../site/playground.js) L4931 のタブクリックハンドラが `keyStr = `${preset ? preset.id : "scheme"}|${target}|${sourceArea.value}`` と `|dce=...` を省略しており、`runCodegenPreview` の `cacheKey` と一致していない。
- **`discount` プリセットの省略記法**: [build_playground_assets.sh](../../scripts/build_playground_assets.sh) が `manifest.json` の `discount.defaultSource` に `...` を含む非コンパイル可能な省略スニペットを格納しており、そのままでは Codegen Preview に渡せない。
- **`scheme-lib` ターゲット未搭載**: [playground-worker.js](../../site/playground-worker.js) および [wasm_codegen_preview_main.scm](../../src/driver/wasm_codegen_preview_main.scm) が `scheme-lib`（`180d_scheme_lib.scm`, `82.8 KB` ソース）を未公開。

本 Issue ではこれら UI/UX・共有 URL・プリセット／ターゲットギャップを一括改善する。

---

## 2. トレーサビリティ / Traceability
- 推奨実装順: **`#1408` → `#1406` → `#1407` → `#1409`**
  - ※ `scheme-lib` ターゲット追加（`180d_scheme_lib.scm` 組込み）は [Issue #1408](./1408-playground-preview-wasm-budget-headroom-and-asset-resync.md) による `7.50 MiB` 予算余裕回復（`>= 512 KiB`）を前提とする。
- 関連資料:
  - [DSN-33-15 デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)
  - [Issue #1308 (出力 DCE Phase 1 / Playground トグル導入)](./closed/1000-1499/1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)
  - [Issue #1355 (全 5 バックエンド出力ラチェット)](./closed/1000-1499/1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)
- 連携 Issue:
  - [Issue #1406 (Playground ライブ Wasm コンパイル `--dce-output` 対応)](./closed/1000-1499/1406-playground-wasm-compiler-dce-and-precompiled-assets.md)
  - [Issue #1408 (`proteus-codegen-preview.wasm` 予算余裕確保 ＆ アセット再同期)](./1408-playground-preview-wasm-budget-headroom-and-asset-resync.md)
- 対象ファイル・テスト:
  - [discount_rules.scm](../../examples/export/discount_rules.scm)
  - [verify_pages_site.py](../../scripts/verify_pages_site.py)
  - [test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)
  - [test_proteus_codegen_preview_wasm_e2e.sh](../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)

---

## 3. セキュリティ・境界・不変条件 / Security & Invariants
- **CWE-20（共有 URL ハッシュ厳格検証）**: `decodeShareHash` で `d`（指定時は厳密に `boolean`）および `t`（指定時は `ALLOWED_CODEGEN_TARGETS` ホワイトリスト完全一致）を検証する。不正型・未知値は Fail-Closed（`null` 返却）で拒否し、既存上限（`SHARE_MAX_HASH = 16384` / `SHARE_MAX_SOURCE = 8192` / `SHARE_MAX_INPUT = 1024` / `SHARE_MAX_FUEL = 100000`）を維持する。
- **CWE-79 / 厳格 CSP**: 削減率メトリクスやツールチップの描画はすべて `textContent` のみを使用し、`innerHTML`・インライン `style`・インライン `script` を一切追加しない（[verify_pages_site.py](../../scripts/verify_pages_site.py) 100% PASS）。
- **CWE-94（`scheme-lib` ライブラリ名固定）**: `wasm_codegen_preview_main.scm` での `#!target=scheme-lib` 生成ライブラリ名は固定定数 `(proteus preview)` とし、外部入力からライブラリ名を組み立てない。
- **Wasm 予算・インポート制約**: `proteus-codegen-preview.wasm` は `< 7.50 MiB`（`7,864,320 B`）、`imports == 4`、ゼロホスト FS を維持する。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [playground.html](../../site/playground.html)（`#pg-codegen-dce` 既定 `aria-pressed="true"` / `DCE: ON`、`#pg-codegen-target` へ `scheme-lib` 追加）
- [ ] [playground.js](../../site/playground.js)（既定 ON、`buildCodegenCacheKey` 共通化、削減率メトリクス表示、`encodeShareState`/`decodeShareHash` `d`/`t` 拡張、JA/EN ツールチップ同期、`discount` 許可、`.sld` DL・`parseCodegenFunctions`）
- [ ] [playground-worker.js](../../site/playground-worker.js)（`ALLOWED_CODEGEN_TARGETS` へ `"scheme-lib"` 追加、`runCodegenPreview` で `preset === "discount"` 許可）
- [ ] [wasm_codegen_preview_main.scm](../../src/driver/wasm_codegen_preview_main.scm)（`#!target=scheme-lib` 対応、固定名 `(proteus preview)`、`%wcp-trunc-suffix`）
- [ ] [mk/sources.mk](../../mk/sources.mk)（`WASM_CODEGEN_PREVIEW_SRCS` へ `$(BACKEND_SCHEME_LIB_PASSES)` 追加、`#1408` 完了後）
- [ ] [build_playground_assets.sh](../../scripts/build_playground_assets.sh)（`discount.defaultSource` を [discount_rules.scm](../../examples/export/discount_rules.scm) 実本文へ置換、`manifest.json` の `codegenPreview.targets` へ `"scheme-lib"` 追加）
- [ ] [manifest.json](../../site/playground-assets/manifest.json)
- [ ] [test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)
- [ ] [test_proteus_codegen_preview_wasm_e2e.sh](../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1407-playground-dce-ux-default-on-metrics-share-url-and-targets`

1. **DCE 既定 ON ＆ キャッシュキー不整合修正**
   - [playground.html](../../site/playground.html) の `#pg-codegen-dce` を `aria-pressed="true"`・初期表示 `DCE: ON` に変更し、[playground.js](../../site/playground.js) の `codegenDceEnabled` 初期値を `true` に変更する。
   - `buildCodegenCacheKey(presetId, target, dce, source)` ヘルパーを新設し、`runCodegenPreview`・`renderCodegenResponse`・L4931 タブクリックハンドラ・削減率参照のすべてで共有する（既存の `|dce=` 欠落バグを解消）。

2. **削減率メトリクス表示（`#pg-codegen-meta`）**
   - 同一 `(preset, target, source)` に対する対向キャッシュ（`dce=0` ↔ `dce=1`）が `codegenPreviewCache` に存在する場合、`#pg-codegen-meta` に比較差分（例: `13.8 KiB → 1.5 KiB (-88.9%)`）を `textContent` で追記する（未計測時は既存サマリーのみ表示し、余分な二重コンパイルは走らせない）。

3. **共有 URL ハッシュの `dce` / `target` 永続化（後方互換）**
   - `encodeShareState` の `v: 1` ペイロードへ任意キー `d`（`boolean`: `codegenDceEnabled`）および `t`（`string`: `codegenTargetSelect.value`）を追加する。
   - `decodeShareHash` で `d`（省略時は `true`、存在時は `typeof === "boolean"` 必須）および `t`（省略時は `"x86-64"`、存在時は `ALLOWED_CODEGEN_TARGETS` 検証必須）を受け入れ、既存の `d`/`t` 無し `v: 1` リンクとの 100% 後方互換を保つ。
   - 初期化処理（L4875-4900 付近）で復元値を `codegenDceEnabled` / `codegenTargetSelect.value` へ反映し、`updateCodegenDceButton()` を呼び出す。

4. **JA/EN ツールチップ文言同期**
   - [playground.js](../../site/playground.js) の `I18N.ja.tips.codegenDce`（L450 付近）および `I18N.en.tips.codegenDce`（L732 付近、旧 `"unused Scheme runtime helpers"`）を、全対応ターゲット（x86-64 / AArch64 / C99 / R7RS Scheme / Scheme-high / Scheme-lib）とライブ Wasm コンパイル（`#1406`）を正確に説明する記述へ同期する。

5. **`discount`（`define-export`）プリセットの Codegen Preview 対応**
   - [build_playground_assets.sh](../../scripts/build_playground_assets.sh) 内の `discount.defaultSource` を、`...` 省略スニペットから [discount_rules.scm](../../examples/export/discount_rules.scm)（全 22 行の有効な `define-export` コード）の実本文読み込みへ置換する（`readOnlySource: true` は維持）。
   - [playground.js](../../site/playground.js)（L4140 `canCodegen` / L3878 `runCodegenPreview`）および [playground-worker.js](../../site/playground-worker.js)（L972 `runCodegenPreview`）で `preset === "discount"` を許可し、`#!mode=scheme` ＋ `#!dce=...` でプレビュー可能にする。

6. **`scheme-lib` ターゲット追加（`#1408` 完了後）**
   - [mk/sources.mk](../../mk/sources.mk) の `WASM_CODEGEN_PREVIEW_SRCS` に `$(BACKEND_SCHEME_LIB_PASSES)`（`src/backends/scheme/180d_scheme_lib.scm`）を追加し、`build/proteus-codegen-preview.wasm < 7.50 MiB` を検証する。
     - ※ 万一予算超過が生じた場合は、`scheme-lib` のみ別 Issue へ切り出しフォールバックする（`MAX_BYTES` は絶対に緩和しない）。
   - [wasm_codegen_preview_main.scm](../../src/driver/wasm_codegen_preview_main.scm) に `#!target=scheme-lib` を配線する（ライブラリ名は固定定数 `(proteus preview)`、`exports` には `(map car (c-export-specs))` を渡す）。`%wcp-trunc-suffix` と `%wcp-emit-target!` を更新する。
   - [playground-worker.js](../../site/playground-worker.js) の `ALLOWED_CODEGEN_TARGETS`、[playground.html](../../site/playground.html) の `<option value="scheme-lib">R7RS Library (.sld)</option>`、[build_playground_assets.sh](../../scripts/build_playground_assets.sh) の `manifest.json` `codegenPreview.targets`、および [playground.js](../../site/playground.js) の `.sld` ダウンロード拡張子・`parseCodegenFunctions` を更新する。

7. **テスト拡充**
   - [test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh): `codegenDceEnabled = true` / `aria-pressed="true"`、`buildCodegenCacheKey` 一貫性、`decodeShareHash` の `d`/`t` 往復・旧 `v: 1` 互換・CWE-20 不正値拒否、`discount` 実本文プレビュー（`eval_discount` / `checksum_bytes` / `echo_bytes` 保持）、JA/EN `I18N.tips` パリティを確認する。
   - [test_proteus_codegen_preview_wasm_e2e.sh](../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh): `#!target=scheme-lib`（決定性、`#!dce=1` 縮小、`define-library (proteus preview)` マーカー）および `discount_rules.scm` の `#!dce=1` 出力確認を追加する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] Playground 初期表示で `#pg-codegen-dce` が `aria-pressed="true"`（`DCE: ON`）かつ `codegenDceEnabled = true` であり、タブクリック時のキャッシュキー不整合が解消されていること
- [ ] 同一入力で DCE OFF / ON 切替後、`#pg-codegen-meta` にバイト差分・削減率が表示されること
- [ ] 共有 URL に `d` / `t` が保存・復元され、旧 `v: 1` リンクとの互換性および不正 `d`/`t` の Fail-Closed 拒否がテストで実証されていること
- [ ] `I18N.ja/en.tips.codegenDce` が全対応ターゲットを正確に説明し、JA/EN キー完全一致を維持していること
- [ ] `discount` プリセット（[discount_rules.scm](../../examples/export/discount_rules.scm) 実本文）が Codegen Preview でコンパイルでき、DCE ON 下で 3 つの `define-export` ルートが保持されること
- [ ] `scheme-lib` ターゲットが選択・生成・`.sld` 保存でき、`build/proteus-codegen-preview.wasm < 7.50 MiB` かつ `imports == 4` であること
- [ ] `python3 scripts/verify_pages_site.py`、`test_playground_site_e2e`、`test_proteus_codegen_preview_wasm_e2e`、`test_backend_dce_ratchet`、および必要に応じ `./bootstrap.sh`（`stage2 == stage3`）・`bash .githooks/pre-commit`・`SKIP_STATIC_GATES=1 make test_fast`・`make test_verify_regression` がすべて 100% PASS すること
