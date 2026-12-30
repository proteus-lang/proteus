---
ID: 1409
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Playground スリムコンパイル経路と CLI フル経路の最適化ギャップ縮小（軽量 CP0 導入 ＆ UI 明記） (ID: 1409)

## 1. 概要 / Summary
[wasm_codegen_preview_main.scm](../../src/driver/wasm_codegen_preview_main.scm) の `%wcp-slim-compile-to-lir`（および [wasm_compiler_main.scm](../../src/driver/wasm_compiler_main.scm) の `%wc-slim-lir`）は、Wasm バイナリサイズ削減のため `050_cp0` / `060_lvn` / `080_annotator` / `090_rtyper` / `132_lir_braun_ssa` / `133_lir_peephole` および x86-64/AArch64 ピープホールを通らないスリム経路となっている。

そのため `(+ 1 1)` のような単純例では Pass 135 だけで大幅に縮約できる一方、分岐や束縛を含む実プログラムでは CLI フル経路（`bin/proteus --dce-output`）より冗長なコードが生成される。本 Issue では Wasm サイズ予算内で導入可能な軽量前段最適化（例：`050_cp0`）の有効化を検討するとともに、Playground UI 上にスリム経路である旨とフル最適化用 CLI コマンドを明記する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-15 デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)
  - [DSN-33-12 階層型最適化パイプライン設計書](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [Issue #1355 (全 5 バックエンド出力ラチェット)](./closed/1000-1499/1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)
  - [Issue #1405 (`proteus-codegen-preview.wasm` サイズダイエット)](./closed/1000-1499/1405-wasm-codegen-preview-size-diet-post-dce-phase3.md)
- 連携 Issue:
  - [Issue #1406 (Playground ライブ Wasm コンパイル `--dce-output` 対応)](./1406-playground-wasm-compiler-dce-and-precompiled-assets.md)
  - [Issue #1408 (`proteus-codegen-preview.wasm` 予算余裕確保 ＆ アセット再同期)](./1408-playground-preview-wasm-budget-headroom-and-asset-resync.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [wasm_codegen_preview_main.scm](../../src/driver/wasm_codegen_preview_main.scm)
- [ ] [wasm_compiler_main.scm](../../src/driver/wasm_compiler_main.scm)
- [ ] [050_cp0.scm](../../src/frontends/scheme/050_cp0.scm)
- [ ] [mk/sources.mk](../../mk/sources.mk)
- [ ] [playground.js](../../site/playground.js)
- [ ] [test_proteus_codegen_preview_wasm_e2e.sh](../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)
- [ ] [test_backend_dce_ratchet.sh](../../tests/backend/test_backend_dce_ratchet.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1409-playground-slim-pipeline-opt-parity-and-ui-disclosure`

> （`polish-issue` フェーズで詳細化予定）

1. 代表題材（`fib10`, `discount_rules`, 定数畳み込み＋分岐例）で Playground スリム経路と CLI フル経路の生成サイズ・命令数ギャップを定量比較する。
2. `050_cp0.scm`（または定数伝播・不要束縛除去の最小サブセット）をスリム経路へ導入した際の Wasm サイズ増分を測定し、7.5 MiB 予算内（`#1408` 後）に収まる構成を採用する。
3. Playground Codegen Preview のガイド／メタ表示に「スリムコンパイル経路（フル最適化・ピープホールは CLI 版で有効）」の注記と対応 CLI コマンドを追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] （`polish-issue` フェーズで詳細化予定）
