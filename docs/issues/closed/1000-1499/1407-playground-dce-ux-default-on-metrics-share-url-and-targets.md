---
ID: 1407
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] Playground Codegen Preview の DCE UX 強化（既定 ON・削減率表示・共有 URL 永続化・文言同期・`discount` / `scheme-lib` 対応） (ID: 1407)

## 1. 概要 / Summary
Playground Codegen Preview の UX ギャップを一括解消した:
- **DCE 既定 ON**: [playground.html](../../../../site/playground.html) の `#pg-codegen-dce`（`aria-pressed="true"`, `DCE: ON`）と [playground.js](../../../../site/playground.js) の `codegenDceEnabled = true` を同期。
- **キャッシュキー不整合バグ修正 ＆ 削減率表示**: `buildCodegenCacheKey` を新設してタブクリック時の `|dce=` 欠落バグを解消し、対向キャッシュ（`dce=0` ↔ `dce=1`）存在時に `#pg-codegen-meta` へバイト差分・削減率（`formatCodegenDceDelta`, `textContent` のみ）を表示。
- **共有 URL `d`/`t` 永続化**: `encodeShareState` / `decodeShareHash` に後方互換かつ CWE-20 ホワイトリスト検証付きの `d`（`boolean`）・`t`（ターゲット名）を追加。
- **JA/EN ツールチップ・ガイド文言同期**: 旧 `"unused Scheme runtime helpers"` を全 6 ターゲット＋ライブ Wasm コンパイル対応の記述へ更新。
- **`discount` 実本文プレビュー**: [build_playground_assets.sh](../../../../scripts/build_playground_assets.sh) の省略スニペット（`...`）を [discount_rules.scm](../../../../examples/export/discount_rules.scm) 実本文へ置換し、Codegen Preview で許可。
- **`scheme-lib` ターゲット追加**: プレビュー非到達の `src/backends/c/160c_c_export.scm` を除外（Fail-Closed スタブ 1 件）して `src/backends/scheme/180d_scheme_lib.scm` を `WASM_CODEGEN_PREVIEW_SRCS` へ組み込み、`MAX_BYTES`（`7.50 MiB`）非緩和のまま **`7,856,574 B`（`7.49 MiB`, 余白 `+7,746 B`）** で 6 ターゲット（`x86-64`, `aarch64`, `c`, `scheme`, `scheme-high`, `scheme-lib`）対応を実現（余白拡大は [`#1408`](../../1408-playground-preview-wasm-budget-headroom-and-asset-resync.md)）。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-15 デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](../../../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)
  - [Issue #1308 (出力 DCE Phase 1 / Playground トグル導入)](./1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)
  - [Issue #1355 (全 5 バックエンド出力ラチェット)](./1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)
- 連携 Issue:
  - [Issue #1406 (Playground ライブ Wasm コンパイル `--dce-output` 対応)](./1406-playground-wasm-compiler-dce-and-precompiled-assets.md)
  - [Issue #1408 (`proteus-codegen-preview.wasm` 予算余裕確保 ＆ アセット再同期)](../../1408-playground-preview-wasm-budget-headroom-and-asset-resync.md)
- 対象ファイル・テスト:
  - [discount_rules.scm](../../../../examples/export/discount_rules.scm)
  - [verify_pages_site.py](../../../../scripts/verify_pages_site.py)
  - [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)
  - [test_proteus_codegen_preview_wasm_e2e.sh](../../../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)

---

## 3. セキュリティ・境界・不変条件 / Security & Invariants
- **CWE-20（共有 URL ハッシュ厳格検証）**: `decodeShareHash` で `d`（指定時 `typeof === "boolean"` 必須）および `t`（指定時 `validTargets` 6 種完全一致必須）を検証し、不正型・未知値は Fail-Closed（`null`）で拒否。既存上限（`SHARE_MAX_HASH = 16384` / `SHARE_MAX_SOURCE = 8192` / `SHARE_MAX_INPUT = 1024` / `SHARE_MAX_FUEL = 100000`）維持。
- **CWE-79 / 厳格 CSP**: 削減率メトリクス・ツールチップ描画は `textContent` のみ（`verify_pages_site.py` 100% PASS）。
- **CWE-94（`scheme-lib` ライブラリ名固定）**: `wasm_codegen_preview_main.scm` の `#!target=scheme-lib` は固定定数 `(proteus preview)` を使用し、外部入力からライブラリ名を組み立てない。
- **Wasm 予算・インポート制約**: `proteus-codegen-preview.wasm` `7,856,574 B`（`< 7,864,320 B` / `7.50 MiB`）、`imports == 4`、ゼロホスト FS。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [mk/sources.mk](../../../../mk/sources.mk)（`WASM_CODEGEN_PREVIEW_SRCS` から `160c_c_export.scm` 除外、`$(BACKEND_SCHEME_LIB_PASSES)` 追加）
- [x] [wasm_codegen_preview_stubs.scm](../../../../src/driver/wasm_codegen_preview_stubs.scm)（`%c-export-emit-runtime-and-wrappers!` Fail-Closed スタブ追加）
- [x] [wasm_codegen_preview_main.scm](../../../../src/driver/wasm_codegen_preview_main.scm)（`#!target=scheme-lib`、固定名 `(proteus preview)`、`%wcp-trunc-suffix`、`map car*`）
- [x] [playground.html](../../../../site/playground.html)（`#pg-codegen-dce` 既定 ON、`#pg-codegen-target` へ `scheme-lib` 追加）
- [x] [playground.js](../../../../site/playground.js)（既定 ON、`CODEGEN_CACHE_MAX = 16`、`buildCodegenCacheKey`、`formatCodegenDceDelta`、`encodeShareState`/`decodeShareHash` `d`/`t` 拡張、JA/EN ツールチップ同期、`discount` 許可、`.sld` DL・`parseCodegenFunctions`、`tabCodegenBtn` 参照修正）
- [x] [playground-worker.js](../../../../site/playground-worker.js)（`ALLOWED_CODEGEN_TARGETS` へ `"scheme-lib"` 追加、`runCodegenPreview` で `preset === "discount"` 許可）
- [x] [build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)（`discount.defaultSource` を [discount_rules.scm](../../../../examples/export/discount_rules.scm) 実本文へ置換、`targets` へ `"scheme-lib"` 追加）
- [x] [manifest.json](../../../../site/playground-assets/manifest.json)
- [x] [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)
- [x] [test_proteus_codegen_preview_wasm_e2e.sh](../../../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)

---

## 5. 実装内容 / Implementation Summary
Branch: `feat/1407-playground-dce-ux-default-on-metrics-share-url-and-targets`

1. **`scheme-lib` 組込みと到達不能 `160c_c_export.scm` 分離**: `mk/sources.mk` と `wasm_codegen_preview_stubs.scm` で `160c_c_export.scm` を分離し、`180d_scheme_lib.scm` を追加。`wasm_codegen_preview_main.scm` に `#!target=scheme-lib`（`(emit-scheme-lib lir gc-mode (list (cons 'lib-name '(proteus preview))))`）を配線。
2. **DCE 既定 ON・キャッシュキー共通化・削減率表示**: `playground.html` / `playground.js` で既定 ON に変更し、`buildCodegenCacheKey` でキャッシュキーを統一（タブクリック時の `|dce=` 欠落バグを解消）。`CODEGEN_CACHE_MAX = 16` に拡大し、`formatCodegenDceDelta` で OFF/ON 対比差分を `#pg-codegen-meta` に表示。あわせて `codegenDceBtn` ハンドラの未定義 `tabCodegenBtn` 参照を `tabBtns.codegen` へ修正。
3. **共有 URL `d`/`t` 永続化・文言同期**: `encodeShareState` / `decodeShareHash` へ CWE-20 検証付き・旧 `v: 1` 後方互換の `d` / `t` キーを追加。`I18N.ja/en.tips.codegenDce`・`tabGuides.codegen`・`codegenIdle`・`tips.tabCodegen` を全 6 ターゲット＋ライブ Wasm 説明へ同期。
4. **`discount` 実本文プレビュー ＆ `.sld` UI 対応**: `build_playground_assets.sh` の `discount.defaultSource` を `examples/export/discount_rules.scm` 実本文へ置換し、UI/Worker で `discount` プレビューを解禁。`parseCodegenFunctions` のインデント定義対応と `.sld` ダウンロード拡張子を追加。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] Playground 初期表示で `#pg-codegen-dce` が `aria-pressed="true"`（`DCE: ON`）かつ `codegenDceEnabled = true` であり、タブクリック時のキャッシュキー不整合が解消されていること
- [x] 同一入力で DCE OFF / ON 切替後、`#pg-codegen-meta` にバイト差分・削減率が表示されること
- [x] 共有 URL に `d` / `t` が保存・復元され、旧 `v: 1` リンクとの互換性および不正 `d`/`t` の Fail-Closed 拒否がテストで実証されていること
- [x] `I18N.ja/en.tips.codegenDce` が全対応ターゲットを正確に説明し、JA/EN キー完全一致を維持していること
- [x] `discount` プリセット（[discount_rules.scm](../../../../examples/export/discount_rules.scm) 実本文）が Codegen Preview でコンパイルでき、DCE ON 下で 3 つの `define-export` ルートが保持されること
- [x] `scheme-lib` ターゲットが選択・生成・`.sld` 保存でき、`build/proteus-codegen-preview.wasm < 7.50 MiB`（`7,856,574 B` / `7.49 MiB`）かつ `imports == 4` であること
- [x] `python3 scripts/verify_pages_site.py`、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff` 0 diff）、`make test_verify_regression`、`test_playground_site_e2e`、`test_proteus_codegen_preview_wasm_e2e`、`test_backend_dce_ratchet` がすべて 100% PASS すること

---

## 7. 実測結果 / Measured Results

| 指標 / ケース | 結果 | 備考 |
|---|---|---|
| `proteus-codegen-preview.wasm` | **`7,856,574 B` (`7.49 MiB`)** | `MAX_BYTES = 7,864,320 B` に対し余白 `+7,746 B` / `imports=4` / `[SYNC OK]` |
| `scheme/scheme-lib` (`fib10`, `#!dce=0 → 1`) | `26,199 B → 15,827 B` (**`-39.6%`**) | `57.24 ms` / `(define-library (proteus preview)` |
| `cogen/scheme-lib` | `23,608 B` (`83.81 ms`) | `fn_proteus_fn_eval_rule` 保持 |
| `discount/scheme` (`#!dce=0 → 1`) | `31,025 B → 25,611 B` (**`-17.5%`**) | 3 つの `define-export` ルート保持 |
| `discount/scheme-lib` (`#!dce=0 → 1`) | `36,860 B → 26,326 B` (**`-28.6%`**) | 3 つの `define-export` ルート保持 |
| `discount/c` (`#!dce=0 → 1`) | `81,870 B → 33,642 B` (**`-58.9%`**) | 3 つの `define-export` ルート保持 |
| `discount/x86-64` (`#!dce=0 → 1`) | `137,310 B → 97,377 B` (**`-29.1%`**) | 3 つの `define-export` ルート保持 |
| `discount/aarch64` (`#!dce=0 → 1`) | `27,337 B → 12,729 B` (**`-53.4%`**) | 3 つの `define-export` ルート保持 |

### 検証ゲート結果
- `bash .githooks/pre-commit`: **PASS**（`verify_wasm_stubs_parity` 29/40/7/11、`lint_sexpr` 759 ファイル、`verify_pages_site`、`verify_markdown_links`、`verify_public_claims`、残留 `ulisp` 0 件）
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: **0 diff**、全 Tier 2/3 PASS）
- `make test_verify_regression`: **PASS**（73/73）
- `test_proteus_codegen_preview_wasm_e2e`: **PASS**（7/7 グループ、6 ターゲット決定性＋`scheme-lib`＋`discount` 5 ターゲット DCE）
- `test_playground_site_e2e`: **PASS**（4/4 グループ、共有 URL `d`/`t`・CWE-20 負例・`discount` 実本文＋`scheme-lib` スモーク・HTTP 200 全 25 アセット）
- `test_backend_dce_ratchet`: **PASS**（24/24 マトリクス + 5/5 preview + 13/13 意味等価）
- 全 5 主要 Wasm バイナリ `cmp -s` 同期: **PASS**（`[SYNC OK]`）
