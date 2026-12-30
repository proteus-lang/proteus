---
ID: 1406
種別: Feature
優先度: High
ステータス: Open (In Progress)
---

# [FEAT/ENH] Playground ライブ Wasm コンパイル（`proteus-compiler.wasm`）・WAT / LIR タブ ＆ 事前ビルド Wasm アセットの `--dce-output` 対応 (ID: 1406)

## 1. 概要 / Summary
現在 `src/lir/135_lir_dce.scm` が組み込まれているのは `WASM_CODEGEN_PREVIEW_SRCS`（`proteus-codegen-preview.wasm`）のみであり、ライブ Wasm32 コンパイル側の `WASM_COMPILER_SRCS`（[wasm_compiler_main.scm](../../src/driver/wasm_compiler_main.scm) / [170d_wasm_pipeline.scm](../../src/backends/wasm/170d_wasm_pipeline.scm)）には `--dce-output`（`#!dce=<0|1>`）が未接続となっている。

そのため Playground 上で Wasm32 へライブコンパイルした際、ゼロヒープ・GC 関数省略・`initial-pages: 32 → 5` といった Wasm バックエンドの DCE 効果や、DCE 後の縮約済み LIR / WAT タブ出力を確認できない。また [build_playground_assets.sh](../../scripts/build_playground_assets.sh) で事前ビルドしている `discount_rules.wasm` / `mini_rules.wasm` / `rules_eval.wasm` にも `--dce-output` が渡されていない（`proteus cogen` も現状 `*cli-dce-output*` をパイプラインへ未転送）。

### 実測ベースライン（現状）
- `build/proteus-compiler.wasm`: **`8,598,323 B`（`8.20 MiB`）**（予算上限 `10 MiB` = `10,485,760 B` に対し余裕 **`+1,887,437 B` / `+1.80 MiB`**）
- `src/driver/wasm_compiler_stubs.scm`: `55` 行 / `31` 定義（`test_wasm_pipeline_parity_e2e.sh` 上限 `<= 58` 行 / `<= 31` 定義）
- `backend-dce-output?` / `set-backend-dce-output!` は [Issue #1405](./closed/1000-1499/1405-wasm-codegen-preview-size-diet-post-dce-phase3.md) で [backend_driver.scm](../../src/backends/common/backend_driver.scm) へ SSOT 移設済みのため、**新規スタブ追加 0 件**で `135_lir_dce.scm` を接続可能。
- 事前ビルド Wasm の `--dce-output` 効果（実測）:
  - `discount_rules.wasm`: `5,562 B` → **`5,496 B`**（`-66 B`）
  - `rules_eval.wasm`: `76,892 B` → **`76,630 B`**（`-262 B`）
  - `mini_rules.wasm`: `7,066 B` → `7,066 B`（`proteus cogen` が `--dce-output` 未転送のため未変化）

---

## 2. トレーサビリティ / Traceability
- 推奨実装順: **`#1408` → `#1406` → `#1407` → `#1409`**
- 関連資料:
  - [DSN-33-15 デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)
  - [Issue #1308 (出力 DCE Phase 1)](./closed/1000-1499/1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)
  - [Issue #1351 (メモリ非使用ゼロヒープ・Wasm initial-pages 縮小)](./closed/1000-1499/1351-dce-phase3-memory-free-zero-heap-init-and-write-only-global-elim.md)
  - [Issue #1355 (全 5 バックエンド出力ラチェット)](./closed/1000-1499/1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)
  - [Issue #1405 (`proteus-codegen-preview.wasm` サイズダイエット ＆ `backend-dce-output?` SSOT 移設)](./closed/1000-1499/1405-wasm-codegen-preview-size-diet-post-dce-phase3.md)
- 連携 Issue:
  - [Issue #1407 (Playground DCE UX 強化)](./1407-playground-dce-ux-default-on-metrics-share-url-and-targets.md)
  - [Issue #1408 (`proteus-codegen-preview.wasm` 予算余裕確保 ＆ アセット再同期)](./1408-playground-preview-wasm-budget-headroom-and-asset-resync.md)
  - [Issue #1409 (Playground スリム経路最適化ギャップ縮小)](./1409-playground-slim-pipeline-opt-parity-and-ui-disclosure.md)
- 対象テスト・スクリプト:
  - [test_proteus_compiler_wasm_e2e.sh](../../tests/backend/test_proteus_compiler_wasm_e2e.sh)
  - [test_wasm_pipeline_parity_e2e.sh](../../tests/backend/test_wasm_pipeline_parity_e2e.sh)
  - [test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)
  - [test_backend_dce_ratchet.sh](../../tests/backend/test_backend_dce_ratchet.sh)
  - [verify_wasm_stubs_parity.py](../../scripts/verify_wasm_stubs_parity.py)

---

## 3. セキュリティ・境界・不変条件 / Security & Invariants
- **CWE-20（厳格なヘッダ入力検証）**: `%wc-parse-headers` で `#!mode=<scheme|cogen>` および `#!dce=<0|1>` をホワイトリスト検証し、不正値は Fail-Closed（例: `"unsupported dce mode (CWE-20)"`）で拒否する。
- **CWE-400（サイズ・出力上限制御）**: 既存の `stdin <= 32 KiB`（`*wc-max-input-bytes*`）、`WAT <= 256 KiB`（`*wc-max-wat-bytes*`）、`LIR <= 64 KiB`（`*wc-max-lir-bytes*`）を維持する。
- **例外安全**: `(set-backend-dce-output! #t)` の切替は `guard` で囲み、正常・例外いずれの経路でも直前のフラグ値へ復元する。
- **Fail-Closed ゼロヒープ判定**: `stdlib.wasm.o` がリンクされる場合（`need-std?` が `#t`）および `define-export` ライブラリ（`has-exports?` が `#t`）では **絶対に `zero-heap?` を有効化しない**（`stdlib` 内のヒープ確保破壊を防止）。
- **純粋インメモリ・ゼロ FS 契約**: [170d_wasm_pipeline.scm](../../src/backends/wasm/170d_wasm_pipeline.scm) にホスト FS 呼出しを持ち込まない。`proteus-compiler.wasm` は `imports == 4`、`< 10 MiB`、`hof` コンパイル時間 `< 750 ms` を維持する。
- **セルフホスティング制約**: 2 引数 `+` / `*`、第一級 `car` / `cdr` 回避、ゼロ Gauche 依存（`lint_sexpr` / `verify_zero_gauche` PASS）、`wasm_compiler_main.scm < 400` 行、`wasm_compiler_stubs.scm <= 58` 行 / `<= 31` 定義。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [mk/sources.mk](../../mk/sources.mk)（`WASM_COMPILER_SRCS` へ `src/lir/135_lir_dce.scm` 追加）
- [ ] [wasm_compiler_main.scm](../../src/driver/wasm_compiler_main.scm)（`%wc-parse-headers` 複数ヘッダ対応、`'dce?` 伝播、400 行未満維持）
- [ ] [170d_wasm_pipeline.scm](../../src/backends/wasm/170d_wasm_pipeline.scm)（`dce?` オプション対応、縮約後 `eff-lir` 返却、`need-std? = #f` 時のゼロヒープ経路分岐）
- [ ] [170_backend_wasm.scm](../../src/backends/wasm/170_backend_wasm.scm)（必要に応じ `build-wasm32-linked-module-bv` の `zero-heap?` 整合性確認）
- [ ] [cogen.scm](../../src/workbench/cogen.scm) / [driver.scm](../../src/driver/driver.scm)（`proteus cogen --dce-output` から `*cli-dce-output*` を `wasm-pipeline-compile-cogen-source` へ転送）
- [ ] [playground-worker.js](../../site/playground-worker.js)（`compileAndRun` / `runTowerBenchmark` で `#!dce=1\n` 付与および `dce` 応答返却）
- [ ] [playground.js](../../site/playground.js)（`compileCurrent` からの `dce` 伝播、コンパイル通知・WAT/LIR タブ反映）
- [ ] [build_playground_assets.sh](../../scripts/build_playground_assets.sh)（`rules_eval.wasm` / `mini_rules.wasm` / `discount_rules.wasm` および対応 `.wat` へ `--dce-output` 適用）
- [ ] [manifest.json](../../site/playground-assets/manifest.json)（アセットサイズ再同期）
- [ ] [test_proteus_compiler_wasm_e2e.sh](../../tests/backend/test_proteus_compiler_wasm_e2e.sh)（Group 13 追加）
- [ ] [test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)（`proteus-compiler.wasm` `#!dce=1` スモーク ＆ 事前ビルド成果物回帰検証）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1406-playground-wasm-compiler-dce-and-precompiled-assets`

1. **Wasm コンパイラ構成・ヘッダ解析拡張**
   - [mk/sources.mk](../../mk/sources.mk) の `WASM_COMPILER_SRCS` へ `src/lir/135_lir_dce.scm` を追加する（新規スタブ追加なし。`backend-dce-output?` は `backend_driver.scm` に既存）。
   - [wasm_compiler_main.scm](../../src/driver/wasm_compiler_main.scm) の単一ヘッダ解析 `%wc-parse-header` を、任意順の複数ヘッダ（`#!mode=<scheme|cogen>` / `#!dce=<0|1>`）を解析する `%wc-parse-headers` ループへ置換する（不正値は CWE-20 エラーで Fail-Closed 拒否、ファイル全体 `< 400` 行を厳守）。
   - `%wc-compile-scheme!` / `%wc-compile-cogen!` から `(cons 'dce? dce?)` をパイプラインへ渡す。

2. **統一 Wasm パイプライン DCE 統合 ＆ ゼロヒープ経路修正（重要）**
   - [170d_wasm_pipeline.scm](../../src/backends/wasm/170d_wasm_pipeline.scm) の `wasm-pipeline-compile-scheme-forms` / `wasm-pipeline-compile-cogen-source` に `dce?` オプション（既定 `#f`）を追加し、有効時は `lir-dce-program`（`c-tu? . #f`, `extra-roots . (map car (c-export-specs))`）で `eff-lir` を生成した上で、`guard` 付き `(set-backend-dce-output! #t)` 下でバイナリ発行を行う。
   - **重要ピットフォール回避**: `stdlib-mode = 'obj` かつ `host-mode = 'wasm-js` かつ `(not has-exports?)` の経路では、`wasm-pipeline-emit-scheme-bv` が `build-wasm32-obj-bv-opts` + `wasm-link-objects-bv` → `build-wasm32-linked-module-bv`（`170_backend_wasm.scm` L3064-3077）を通るため、`gc-mode = 'hybrid` のままだと `gc-enabled? = #t` となり `zero-heap?`（`initial-pages: 32 → 5` ＆ GC 関数省略）が抑止される。
     - 修正: `need-std?`（`(or needs-num? (wasm-obj-needs-extern-tu? user-obj-bv))`）確定後に、`(and (backend-dce-output?) (not need-std?) (not (%wasm-program-uses-heap? lir funcs main-body fn-syms gc-mode)))` を満たす場合のみ、`build-wasm32-module-bv-opts` 直接発行または `wasm-link-objects-bv` への `(cons 'gc-mode 'none)` 渡しで GC 関数省略・`initial-pages: 32 → 5` を発火させる。`need-std? = #t` または `has-exports? = #t` では必ず Fail-Closed（ヒープ／GC 維持）とする。
   - 返却ベクタ `(vector bv eff-lir has-exports? eff-host-mode)` には DCE 後 `eff-lir` を格納し、WAT / LIR タブ双方に縮約結果を反映させる。

3. **CLI `proteus cogen --dce-output` 転送**
   - [cogen.scm](../../src/workbench/cogen.scm) / [driver.scm](../../src/driver/driver.scm) の `cogen` サブコマンド実行経路で `(car *cli-dce-output*)` を `wasm-pipeline-compile-cogen-source` へ転送する（既定 `--no-dce-output` を維持し、既存出力へ影響なし）。

4. **Playground UI / Worker 接続**
   - [playground-worker.js](../../site/playground-worker.js) の `compileAndRun`（および `runTowerBenchmark` 内のライブ特化呼出し）で `msg.dce === true` 時に `#!dce=1\n` を `#!mode=...` の前に付与し、`readyPayload` / 完了レスポンスに `dce: Boolean(msg.dce)` を含める。
   - [playground.js](../../site/playground.js) の `compileCurrent` から現在の `codegenDceEnabled`（`#1407` 未完了環境ではフォールバックで明示制御可能）を渡し、コンパイル完了通知・WAT / LIR タブ表示へ `[DCE]` 反映する。

5. **事前ビルド Wasm アセットの `--dce-output` 適用・再同期**
   - [build_playground_assets.sh](../../scripts/build_playground_assets.sh) で以下に `--dce-output` を付与する（既存 `--no-dce-output` CLI 挙動は維持）:
     - `rules_eval.wasm` / `rules_eval.wat`
     - `mini_rules.wasm` / `mini_rules.wat`（`proteus cogen --dce-output` ＆ 参照 WAT 生成の `export --dce-output`）
     - `discount_rules.wasm` / `discount_rules.wat`（`export --dce-output`）
   - 再ビルドして `site/playground-assets/*` および `manifest.json` を再同期する。

6. **E2E・契約テスト追加**
   - [test_proteus_compiler_wasm_e2e.sh](../../tests/backend/test_proteus_compiler_wasm_e2e.sh) に Group 13 を追加:
     - `#!dce=1` vs `#!dce=0` 比較: `(+ 1 1)`（`initial-pages: 32 → 5` ＆ バイナリ縮小確認）、`fib(10)`、`hof`（`stdlib` リンク時はヒープ保持・意味等価）、`define-export`（0-import 保持）、`#!mode=cogen`（実行結果一致）。
     - WAT / LIR プレビュー文字数の減少確認。
     - `#!dce=bad` の CWE-20 Fail-Closed 拒否確認。
   - [test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh) に `site/playground-assets/proteus-compiler.wasm` の `#!dce=1` スモーク検証と、`--dce-output` ビルド済みアセット（`mini_rules` 5/5、`rules_eval` 4/4、`discount_rules` 0-import + NULL / `BUFFER_TOO_SMALL` / `FUEL_EXHAUSTED`）の回帰確認を追加する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] `build/proteus-compiler.wasm` が `< 10 MiB`、`imports == 4`、`wasm_compiler_stubs.scm <= 58` 行 / `<= 31` 定義、`wasm_compiler_main.scm < 400` 行、`hof` コンパイル時間 `< 750 ms` を満たすこと
- [ ] `#!dce=1` 指定時の `(+ 1 1)` で `initial-pages: 32 → 5` 縮小および GC 関数省略が確認でき、`hof`（`stdlib.wasm.o` リンク時）および `define-export`（0-import）では Fail-Closed でヒープ／export が保持されること
- [ ] Playground 上のライブ Wasm コンパイルで生成された Wasm・WAT タブ・LIR タブが DCE 後の結果と一致すること
- [ ] `#!dce=bad` 等の不正ヘッダが CWE-20 エラーで Fail-Closed 拒否されること
- [ ] `site/playground-assets/` の `rules_eval.wasm` / `mini_rules.wasm` / `discount_rules.wasm` / `proteus-compiler.wasm` および `manifest.json` が `--dce-output` 適用済み最新ビルドと `cmp -s` 一致し、`discount_rules` / `mini_rules` / `rules_eval` 全検証が PASS すること
- [ ] `./bootstrap.sh`（`stage2 == stage3`）、`make -j4 jit cng vm`、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff` 0 diff）、`make test_verify_regression`、`test_proteus_compiler_wasm_e2e`、`test_wasm_pipeline_parity_e2e`、`test_playground_site_e2e`、`test_backend_dce_ratchet` がすべて 100% PASS すること
