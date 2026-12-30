---
ID: 1406
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-30
---

# [FEAT/ENH] Playground ライブ Wasm コンパイル（`proteus-compiler.wasm`）・WAT / LIR タブ ＆ 事前ビルド Wasm アセットの `--dce-output` 対応 (ID: 1406)

## 1. 概要 / Summary
`WASM_COMPILER_SRCS`（`proteus-compiler.wasm`）へ `src/lir/135_lir_dce.scm` を統合し、`#!dce=<0|1>` ヘッダ解析・統一 Wasm パイプライン（[170d_wasm_pipeline.scm](../../../../src/backends/wasm/170d_wasm_pipeline.scm)）・CLI `proteus cogen --dce-output`・Playground Worker/UI・および事前ビルド Wasm アセット（`discount_rules.wasm` / `rules_eval.wasm` / `mini_rules.wasm`）を一貫して `--dce-output` 対応させた。

[Issue #1405](./1405-wasm-codegen-preview-size-diet-post-dce-phase3.md) で `backend-dce-output?` / `set-backend-dce-output!` が [backend_driver.scm](../../../../src/backends/common/backend_driver.scm) へ SSOT 移設済みであったため、**新規スタブ追加 0 件**（`wasm_compiler_stubs.scm` `55` 行 / `31` 定義維持）で実装を完了した。

---

## 2. トレーサビリティ / Traceability
- 推奨実装順: **`#1408` → `#1406` → `#1407` → `#1409`**
- 関連資料:
  - [DSN-33-15 デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](../../../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)
  - [Issue #1308 (出力 DCE Phase 1)](./1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md)
  - [Issue #1351 (メモリ非使用ゼロヒープ・Wasm initial-pages 縮小)](./1351-dce-phase3-memory-free-zero-heap-init-and-write-only-global-elim.md)
  - [Issue #1355 (全 5 バックエンド出力ラチェット)](./1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)
  - [Issue #1405 (`proteus-codegen-preview.wasm` サイズダイエット ＆ `backend-dce-output?` SSOT 移設)](./1405-wasm-codegen-preview-size-diet-post-dce-phase3.md)
- 連携 Issue:
  - [Issue #1407 (Playground DCE UX 強化)](../../1407-playground-dce-ux-default-on-metrics-share-url-and-targets.md)
  - [Issue #1408 (`proteus-codegen-preview.wasm` 予算余裕確保 ＆ アセット再同期)](../../1408-playground-preview-wasm-budget-headroom-and-asset-resync.md)
  - [Issue #1409 (Playground スリム経路最適化ギャップ縮小)](../../1409-playground-slim-pipeline-opt-parity-and-ui-disclosure.md)
- 対象テスト・スクリプト:
  - [test_proteus_compiler_wasm_e2e.sh](../../../../tests/backend/test_proteus_compiler_wasm_e2e.sh)
  - [test_wasm_pipeline_parity_e2e.sh](../../../../tests/backend/test_wasm_pipeline_parity_e2e.sh)
  - [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)
  - [test_backend_dce_ratchet.sh](../../../../tests/backend/test_backend_dce_ratchet.sh)
  - [verify_wasm_stubs_parity.py](../../../../scripts/verify_wasm_stubs_parity.py)

---

## 3. セキュリティ・境界・不変条件 / Security & Invariants
- **CWE-20（厳格なヘッダ入力検証）**: `%wc-parse-headers` で `#!mode=<scheme|cogen>` および `#!dce=<0|1>` をホワイトリスト検証し、不正値（`#!dce=bad`, `#!dce=2` 等）を `"unsupported dce mode (CWE-20)"` で Fail-Closed 拒否。
- **CWE-400（サイズ・出力上限制御）**: 既存の `stdin <= 32 KiB`（`*wc-max-input-bytes*`）、`WAT <= 256 KiB`（`*wc-max-wat-bytes*`）、`LIR <= 64 KiB`（`*wc-max-lir-bytes*`）を維持。
- **例外安全**: `(set-backend-dce-output! #t)` の切替を `guard` で囲み、正常・例外いずれの経路でも直前のフラグ値へ復元。
- **Fail-Closed ゼロヒープ判定**: `stdlib.wasm.o` がリンクされる場合（`need-std?` が `#t`）および `define-export` ライブラリ（`has-exports?` が `#t`）では `zero-heap?` を有効化せず、ヒープ／GC を保持。
- **純粋インメモリ・ゼロ FS 契約**: [170d_wasm_pipeline.scm](../../../../src/backends/wasm/170d_wasm_pipeline.scm) のホスト FS 呼出し 0 件を維持。`proteus-compiler.wasm` は `imports == 4`、`< 10 MiB`、`hof` コンパイル時間 `< 750 ms`。
- **セルフホスティング制約**: 2 引数 `+` / `*`、第一級 `car` 回避（`car*` 使用）、ゼロ Gauche 依存（`lint_sexpr` / `verify_zero_gauche` PASS）、`wasm_compiler_main.scm` `372` 行（`< 400` 行）、`wasm_compiler_stubs.scm` `55` 行 / `31` 定義。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [mk/sources.mk](../../../../mk/sources.mk)（`WASM_COMPILER_SRCS` へ `src/lir/135_lir_dce.scm` 追加）
- [x] [wasm_compiler_main.scm](../../../../src/driver/wasm_compiler_main.scm)（`%wc-parse-headers` 複数ヘッダ対応、`'dce?` 伝播、`372` 行）
- [x] [170d_wasm_pipeline.scm](../../../../src/backends/wasm/170d_wasm_pipeline.scm)（`dce?` オプション対応、縮約後 `eff-lir` 返却、`need-std? = #f` 時のゼロヒープ経路分岐、`wasm-pipeline-compile-cogen-source-opts` 追加、`map car*`）
- [x] [module_header.scm](../../../../src/core/module_header.scm)（`wasm-pipeline-compile-cogen-source-opts` 公開）
- [x] [driver.scm](../../../../src/driver/driver.scm)（`--cogen --emit-embedded-package` で `(cons 'dce? (car *cli-dce-output*))` を転送）
- [x] [playground-worker.js](../../../../site/playground-worker.js)（`compileAndRun` / `runTowerBenchmark` で `#!dce=1\n` 付与および `dce` 応答返却）
- [x] [playground.js](../../../../site/playground.js)（`compileCurrent` / `runTowerBenchmark` からの `dce` 伝播、`compileNotice` / `infoPre` への DCE 反映）
- [x] [build_playground_assets.sh](../../../../scripts/build_playground_assets.sh)（`rules_eval.wasm` / `mini_rules.wasm` / `discount_rules.wasm` および対応 `.wat` へ `--dce-output` 適用）
- [x] [manifest.json](../../../../site/playground-assets/manifest.json)（アセットサイズ再同期）
- [x] [test_proteus_compiler_wasm_e2e.sh](../../../../tests/backend/test_proteus_compiler_wasm_e2e.sh)（Group 13 追加）
- [x] [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)（`proteus-compiler.wasm` `#!dce=1` スモーク ＆ Worker/UI 伝播確認）

---

## 5. 実装内容 / Implementation Summary
Branch: `feat/1406-playground-wasm-compiler-dce-and-precompiled-assets`

1. **Wasm コンパイラ構成・複数ヘッダ解析**: `WASM_COMPILER_SRCS` に `src/lir/135_lir_dce.scm` を追加し、`wasm_compiler_main.scm` の `%wc-parse-header` を `#!mode=<scheme|cogen>` / `#!dce=<0|1>` を任意順で解析する `%wc-parse-headers` へ拡張（`372` 行 / スタブ追加 0 件）。
2. **統一 Wasm パイプライン DCE 統合 ＆ ゼロヒープ経路分岐**: `wasm-pipeline-compile-scheme-forms` に `dce?`（既定 `#f`）を追加し、`lir-dce-program`（`c-tu? . #f`, `extra-roots . (map car* (c-export-specs))`）および `guard` 付き `set-backend-dce-output!` 下で発行しつつ縮約後 `eff-lir` を返却。`wasm-pipeline-emit-scheme-bv` では `(and (backend-dce-output?) (not need-std?))` の場合のみ `build-wasm32-module-bv-opts` を直接呼び出し、`initial-pages: 32 → 5` と GC 関数省略を実現（`stdlib.wasm.o` リンク時・`define-export` 時は Fail-Closed でヒープ保持）。
3. **Direct Cogen `--dce-output` 転送**: `wasm-pipeline-compile-cogen-source-opts` を追加して [module_header.scm](../../../../src/core/module_header.scm) に公開し、[driver.scm](../../../../src/driver/driver.scm) の `--cogen --emit-embedded-package` から `(car *cli-dce-output*)` を転送。
4. **Playground UI / Worker 接続**: [playground-worker.js](../../../../site/playground-worker.js) と [playground.js](../../../../site/playground.js) で `dce` フラグをライブコンパイル要求・ベンチマークライブ特化・`compileNotice`・`infoPre` へ一貫伝播（既定 OFF 維持、`DCE: ON` 既定化は `#1407`）。
5. **事前ビルド Wasm アセット `--dce-output` 適用 ＆ E2E 拡充**: [build_playground_assets.sh](../../../../scripts/build_playground_assets.sh) の `rules_eval` / `mini_rules` / `discount_rules` ビルドに `--dce-output` を適用して再同期し、`test_proteus_compiler_wasm_e2e.sh` Group 13 および `test_playground_site_e2e.sh` にゼロヒープ／Fail-Closed／0-import dead-branch 除去／CWE-20 テストを追加。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `build/proteus-compiler.wasm` が `< 10 MiB`（実測 `9,081,535 B` / `8.66 MiB`）、`imports == 4`、`wasm_compiler_stubs.scm <= 58` 行 / `<= 31` 定義（`55` 行 / `31` 定義）、`wasm_compiler_main.scm < 400` 行（`372` 行）、`hof` コンパイル時間 `< 750 ms`（単独実測 **`480.72 ms`**）を満たすこと
- [x] `#!dce=1` 指定時の `(+ 1 1)` / `fib(10)` で `initial-pages: 32 → 5` 縮小および GC 関数省略が確認でき、`hof`（`stdlib.wasm.o` リンク時）および `define-export`（0-import）では Fail-Closed でヒープ／export が保持されること
- [x] Playground 上のライブ Wasm コンパイルで生成された Wasm・WAT タブ・LIR タブが DCE 後の結果と一致すること
- [x] `#!dce=bad` / `#!dce=2` 等の不正ヘッダが CWE-20 エラーで Fail-Closed 拒否されること
- [x] `site/playground-assets/` の `rules_eval.wasm` / `mini_rules.wasm` / `discount_rules.wasm` / `proteus-compiler.wasm` および `manifest.json` が `--dce-output` 適用済み最新ビルドと `cmp -s` 一致し、`discount_rules` / `mini_rules` / `rules_eval` 全検証が PASS すること
- [x] `./bootstrap.sh`（`stage2 == stage3`）、`make -j4 jit cng vm`、`bash .githooks/pre-commit`、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff` 0 diff）、`make test_verify_regression`、`test_proteus_compiler_wasm_e2e`、`test_wasm_pipeline_parity_e2e`、`test_playground_site_e2e`、`test_backend_dce_ratchet`、`test_proteus_codegen_preview_wasm_e2e` がすべて 100% PASS すること

---

## 7. 実測結果 / Measured Results

### アーティファクトサイズ
| アーティファクト | 変更前 | 変更後 | 差分 | 備考 |
|---|---:|---:|---:|---|
| `proteus-compiler.wasm` | `8,598,323 B` (`8.20 MiB`) | **`9,081,535 B` (`8.66 MiB`)** | `+483,212 B` | 上限 `10 MiB` に対し余白 `+1.34 MiB` / `imports=4` / `[SYNC OK]` |
| `discount_rules.wasm` | `5,562 B` | **`5,496 B`** | `-66 B` | `imports=0` / `wat 2,625 → 2,588` 行 / 同期済み |
| `rules_eval.wasm` | `76,892 B` | **`76,630 B`** | `-262 B` | `imports=4` / 同期済み |
| `mini_rules.wasm` | `7,066 B` | `7,066 B` | `0 B` | `imports=4` / 同期済み |
| `proteus-codegen-preview.wasm` | `7,453,374 B` (`site/`) | `7,700,586 B` | `+247,212 B` | `< 7.50 MiB` / 予算余裕回復は [`#1408`](../../1408-playground-preview-wasm-budget-headroom-and-asset-resync.md) / `[SYNC OK]` |
| `proteus-cc.wasm` | `6,098,627 B` | `6,141,145 B` | `+42,518 B` | `imports=4` / `[SYNC OK]` |
| `proteus-vm.wasm` | `6,559,572 B` | `6,559,572 B` | `0 B` | `imports=4` / `[SYNC OK]` |
| `proteus-net-vm.wasm` | `3,893,444 B` | `3,893,444 B` | `0 B` | `imports=4` / `[SYNC OK]` |
| `bin/proteus-boot` | `15,009,576 B` | `15,009,640 B` | `+64 B` | SHA-256 `870fb7627d7e852a6881fbae25b9218638e638c3caa1004c58f7d55bb19806af` |

### `proteus-compiler.wasm` `#!dce=0` → `#!dce=1` 効果
| ケース | Wasm サイズ | `initial-pages` | WAT 長 | LIR 長 | 備考 |
|---|---:|---:|---:|---:|---|
| `(+ 1 1)` | `5,765 → 5,081 B` | **`32 → 5`** | `54,384 → 44,428` | `485 → 136` | ゼロヒープ・GC 関数省略・`rc=2` |
| `fib(10)` | `6,417 → 5,767 B` | **`32 → 5`** | `64,520 → 55,356` | `2,417 → 2,217` | ゼロヒープ・`rc=55` |
| `hof` (`stdlib` リンク) | `488,035 → 488,035 B` | `32`（維持） | — | — | Fail-Closed ヒープ保持・`stdout="220"` |
| `define-export` (0-import, dead branch) | `3,335 → 2,961 B` | — | — | `dead_helper` 除去 | `imports=0`・`add2(19,23)=42` |
| `#!mode=cogen` | `6,114 → 6,114 B` | — | — | `1,206 → 1,138` | `fields="status"`・`200→1 / 500→0` |

### 検証ゲート結果
- `./bootstrap.sh`: **PASS**（全 14 モジュール・`proteus_kernel_stdlib (.s/.o)`・最終 ELF `stage2 == stage3` ビット完全一致、SHA-256 `870fb7627d7e852a6881fbae25b9218638e638c3caa1004c58f7d55bb19806af`）
- `bash .githooks/pre-commit`: **PASS**（Zero Gauche、`lint_sexpr` 759 ファイル、`verify_module_headers`、`test_r7rs_traceability`、`verify_wasm_stubs_parity` 29/39/7/11、`verify_public_claims`、`verify_markdown_links`、`verify_pages_site`、残留 `ulisp` 0 件）
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: **0 diff**、全 Tier 2/3 PASS）
- `make test_verify_regression`: **PASS**（73/73）
- `test_proteus_compiler_wasm_e2e`: **PASS**（13/13）
- `test_wasm_pipeline_parity_e2e`: **PASS**（4/4、単独実行 `hof compile budget: 480.72 ms < 750 ms`）
- `test_playground_site_e2e`: **PASS**（4/4、HTTP 200 全 25 アセット）
- `test_backend_dce_ratchet`: **PASS**（24/24 マトリクス + 5/5 preview + 13/13 意味等価 + 5/5 セルフテスト）
- `test_proteus_codegen_preview_wasm_e2e`: **PASS**（7/7）
