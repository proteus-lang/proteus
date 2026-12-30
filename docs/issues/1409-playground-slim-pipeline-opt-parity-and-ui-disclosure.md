---
ID: 1409
種別: Feature
優先度: Medium
ステータス: Open (In Progress)
---

# [FEAT/ENH] Playground スリムコンパイル経路と CLI フル経路の最適化ギャップ縮小（軽量 CP0 導入 ＆ UI 明記） (ID: 1409)

## 1. 概要 / Summary
[wasm_codegen_preview_main.scm](../../src/driver/wasm_codegen_preview_main.scm) の `%wcp-slim-compile-to-lir`（および [170d_wasm_pipeline.scm](../../src/backends/wasm/170d_wasm_pipeline.scm) の `wasm-pipeline-slim-compile-to-lir`）は、Wasm バイナリサイズ削減のため `050_cp0` / `060_lvn` / `080_annotator` / `090_rtyper` / `132_lir_braun_ssa` / `133_lir_peephole` および x86-64/AArch64 ピープホールを通らないスリム経路となっている。

そのため `(+ 1 1)` では Pass 135 だけでほぼ CLI と同等まで縮約できる一方、**定数伝播＋条件分岐＋未使用束縛**を含む実プログラム（例: `const_branch`）では **`scheme` で `3.50×`（`+3,739 B`）** のギャップが生じている。本 Issue では `eval_in_language.scm` 非依存のまま [050_cp0.scm](../../src/frontends/scheme/050_cp0.scm) をスリム経路へ導入し、併せて Playground UI 上にスリム経路である旨とフル最適化用 CLI コマンド（`--dce-output`）を明記する。

### 実測ベースライン比較（`build/proteus-codegen-preview.wasm` vs `./bin/proteus build --dce-output`）
| 題材 | ターゲット | `preview_off` | `preview_dce` | `cli_dce` | ギャップ (`preview_dce - cli_dce`) |
|---|---|---:|---:|---:|---:|
| `min_add` | `scheme` | `13,870 B` | `1,543 B` | `1,492 B` | `+51 B` |
| `min_add` | `scheme-high` | `5,734 B` | `1,485 B` | `1,463 B` | `+22 B` |
| `min_add` | `c` | `69,242 B` | `5,876 B` | `5,805 B` | `+71 B` |
| `min_add` | `x86-64` | `126,939 B` | `29,140 B` | `29,123 B` | `+17 B` |
| `min_add` | `aarch64` | `17,553 B` | `1,829 B` | `1,814 B` | `+15 B` |
| **`const_branch`** | **`scheme`** | `18,221 B` | **`5,233 B`** | **`1,494 B`** | **`+3,739 B` (`3.50×`)** |
| **`const_branch`** | `scheme-high` | `11,429 B` | `2,077 B` | `1,465 B` | `+612 B` |
| **`const_branch`** | **`c`** | `72,238 B` | **`7,016 B`** | **`5,807 B`** | **`+1,209 B`** |
| `const_branch` | `x86-64` | `128,732 B` | `29,341 B` | `29,125 B` | `+216 B` |
| **`const_branch`** | `aarch64` | `19,851 B` | `2,051 B` | `1,816 B` | `+235 B` |
| `fib10` | `scheme` | `18,785 B` | `10,853 B` | `10,824 B` | `+29 B` |
| `fib10` | `c` | `72,386 B` | `14,753 B` | `14,978 B` | `-225 B`（CLI は速度重視展開あり） |
| `fib10` | `x86-64` | `129,665 B` | `33,543 B` | `36,796 B` | `-3,253 B`（同上） |
| `fib10` | `aarch64` | `20,617 B` | `6,158 B` | `7,677 B` | `-1,519 B`（同上） |

> `const_branch`: `(let ((x (+ 10 20)) (unused (* 7 8))) (if (> x 25) (+ x 12) (+ unused 99)))`

### 重要な技術調査結果（`050_cp0.scm` の依存関係）
- [050_cp0.scm](../../src/frontends/scheme/050_cp0.scm)（`46,266 B` ソース / `54` 定義 / 文字列 `253 B`）の `(define-picopass ...)` は `bin/proteus` コンパイル時に展開され、実行時は純粋 Scheme AST ウォーカ `cp0-optimize` → `(cp0-opt (cp0-inline-accessors form))` のみで動作する。
- 除外中の `src/core/eval_in_language.scm` への実行時呼出しは **L257–258（`cp0-fold-expr-boxed`）の 2 箇所のみ**:
  - `(ctfe-pure-prim? op)`
  - `(eval-in-language 'L_core (cons op args))`
- したがって Fail-Closed スタブ 2 個（`(define (ctfe-pure-prim? op) #f)`・`(define (eval-in-language lang expr) #f)`）を追加すれば、`eval_in_language.scm` 本体の肥大化ゼロで既存の `fold-const-op-boxed`（`src/core/helpers.scm`）による定数畳み込み・死分岐除去・不要 `let`/`letrec` 除去・`begin` 平坦化が動作する。

---

## 2. トレーサビリティ / Traceability
- 推奨実装順: **`#1408` → `#1406` → `#1407` → `#1409`**
  - ※ `050_cp0.scm` 組込みは [Issue #1408](./closed/1000-1499/1408-playground-preview-wasm-budget-headroom-and-asset-resync.md) による `7.50 MiB` 予算余裕回復（`>= 512 KiB`）を前提とする。
- 関連資料:
  - [DSN-33-15 デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)
  - [DSN-33-12 階層型最適化パイプライン設計書](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [Issue #1355 (全 5 バックエンド出力ラチェット)](./closed/1000-1499/1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)
  - [Issue #1405 (`proteus-codegen-preview.wasm` サイズダイエット)](./closed/1000-1499/1405-wasm-codegen-preview-size-diet-post-dce-phase3.md)
- 連携 Issue:
  - [Issue #1406 (Playground ライブ Wasm コンパイル `--dce-output` 対応)](./closed/1000-1499/1406-playground-wasm-compiler-dce-and-precompiled-assets.md)
  - [Issue #1408 (`proteus-codegen-preview.wasm` 予算余裕確保 ＆ アセット再同期)](./closed/1000-1499/1408-playground-preview-wasm-budget-headroom-and-asset-resync.md)
- 対象スクリプト・テスト:
  - [verify_wasm_stubs_parity.py](../../scripts/verify_wasm_stubs_parity.py)（`verify_slim_pipeline_passes` が `cp0-optimize` を自動検証）
  - [test_wasm_pipeline_parity_e2e.sh](../../tests/backend/test_wasm_pipeline_parity_e2e.sh)
  - [test_proteus_codegen_preview_wasm_e2e.sh](../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)
  - [test_backend_dce_ratchet.sh](../../tests/backend/test_backend_dce_ratchet.sh)
  - [test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)

---

## 3. セキュリティ・境界・不変条件 / Security & Invariants
- **意味等価の完全保持**: 全 11 Playground Scheme スニペット、`#1265` 再入可能 `call/cc` ＋ `dynamic-wind`、`r7rs_aot_sample.scm`、および `discount_rules.scm`（`define-export` ルート保持）で意味変化ゼロであること。
- **アリティ診断の一貫性**: `cp0-optimize` は必ず **`check-arity-all` の後・`anf-all` の前** に挿入し、静的に到達不能な分岐内のアリティ誤りも従来通り診断できるようにする。
- **予算・性能・CSP 不変**:
  - `proteus-codegen-preview.wasm < 7.50 MiB`（`7,864,320 B`）、`proteus-compiler.wasm < 10 MiB`、`imports == 4`
  - `hof` コンパイル時間 `< 750 ms`
  - 動的 CLI コマンド表示は `textContent` のみを使用し、`verify_pages_site.py`（厳格 CSP / ゼロ `innerHTML`）100% PASS。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [mk/sources.mk](../../mk/sources.mk)（`050_cp0.scm` 追加）
- [ ] [wasm_codegen_preview_stubs.scm](../../src/driver/wasm_codegen_preview_stubs.scm)（`ctfe-pure-prim?` / `eval-in-language` Fail-Closed スタブ追加）
- [ ] [wasm_compiler_stubs.scm](../../src/driver/wasm_compiler_stubs.scm)（`proteus-compiler.wasm` にも導入する場合のみ同 2 スタブ追加）
- [ ] [wasm_codegen_preview_main.scm](../../src/driver/wasm_codegen_preview_main.scm)（`%wcp-slim-compile-to-lir` へ `(s6b (cp0-optimize s6))` 挿入）
- [ ] [170d_wasm_pipeline.scm](../../src/backends/wasm/170d_wasm_pipeline.scm)（`wasm-pipeline-slim-compile-to-lir` へ `(s6b (cp0-optimize s6))` 挿入）
- [ ] [playground.js](../../site/playground.js)（`I18N.ja/en.tabGuides.codegen` 注記更新、`#pg-cli-dialog` の動的 `--target=<t> --dce-output` コマンド生成）
- [ ] [build_playground_assets.sh](../../scripts/build_playground_assets.sh) / [manifest.json](../../site/playground-assets/manifest.json)
- [ ] [test_wasm_pipeline_parity_e2e.sh](../../tests/backend/test_wasm_pipeline_parity_e2e.sh)（`wasm_compiler_stubs.scm` 共有時は上限を `<= 62` 行 / `<= 33` 定義へ同期）
- [ ] [test_proteus_codegen_preview_wasm_e2e.sh](../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)
- [ ] [test_backend_dce_ratchet.sh](../../tests/backend/test_backend_dce_ratchet.sh)
- [ ] [test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh)

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1409-playground-slim-pipeline-opt-parity-and-ui-disclosure`

1. **`050_cp0.scm` のスリム経路接続とサイズ／遅延実測**
   - [wasm_codegen_preview_stubs.scm](../../src/driver/wasm_codegen_preview_stubs.scm) に `(define (ctfe-pure-prim? op) #f)` と `(define (eval-in-language lang expr) #f)` を追加する。
   - [mk/sources.mk](../../mk/sources.mk) の `WASM_COMPILER_FRONTEND_SRCS` へ `src/frontends/scheme/050_cp0.scm` を追加し、`proteus-codegen-preview.wasm`（`< 7.50 MiB`）と `proteus-compiler.wasm`（`< 10 MiB`, `hof < 750 ms`）双方の増分を実測する。
     - 共有時は [wasm_compiler_stubs.scm](../../src/driver/wasm_compiler_stubs.scm) に同 2 スタブを追加し、[test_wasm_pipeline_parity_e2e.sh](../../tests/backend/test_wasm_pipeline_parity_e2e.sh) のドキュメント付き上限を `<= 62` 行 / `<= 33` 定義へ同期する。
     - 万一 `proteus-compiler.wasm` のレイテンシ制約に触れる場合は `WASM_CODEGEN_PREVIEW_SRCS` 限定構成へ切り替える。
   - `%wcp-slim-compile-to-lir`（[wasm_codegen_preview_main.scm](../../src/driver/wasm_codegen_preview_main.scm)）および `wasm-pipeline-slim-compile-to-lir`（[170d_wasm_pipeline.scm](../../src/backends/wasm/170d_wasm_pipeline.scm)）で `check-arity-all` と `anf-all` の間に `(s6b (cp0-optimize s6))` を挿入する。

2. **Playground UI 上のスリム経路明記 ＆ 動的 CLI 再現コマンド**
   - [playground.js](../../site/playground.js) の `I18N.ja.tabGuides.codegen` / `I18N.en.tabGuides.codegen` を更新し、「ブラウザ版はスリム経路（desugar + CP0 + ANF + LIR + Pass 135 DCE）で実行され、フル最適化（LVN / Annotator / RTyper / Braun SSA / Peephole）は CLI 版で有効」である旨を明記する。
   - `#pg-cli-dialog`（`cliCodeEl`）へ、現在選択中のターゲットと `--dce-output` を反映した再現コマンド（例: `./bin/proteus build --target=<target> --dce-output -o out.<ext> input.scm`）を動的に出力する（`textContent` のみ使用）。

3. **テスト・ラチェット・アセット再同期**
   - [test_proteus_codegen_preview_wasm_e2e.sh](../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh) および [test_backend_dce_ratchet.sh](../../tests/backend/test_backend_dce_ratchet.sh) に `const_branch` のサイズ・意味等価アサーションを追加する。
   - [test_playground_site_e2e.sh](../../tests/backend/test_playground_site_e2e.sh) にスリム経路注記（JA/EN）および動的 CLI `--dce-output` コマンド生成の検証を追加する。
   - [build_playground_assets.sh](../../scripts/build_playground_assets.sh) で `site/playground-assets/*` を再同期する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] `const_branch` の `preview_dce` 出力サイズが以下に収束し、CLI 実行結果と意味等価であること:
  - `scheme`: `5,233 B` → **`<= 1,800 B`**（`> 65%` 削減）
  - `c`: `7,016 B` → **`<= 6,200 B`**
  - `aarch64`: `2,051 B` → **`<= 1,900 B`**
- [ ] `build/proteus-codegen-preview.wasm < 7.50 MiB`、`build/proteus-compiler.wasm < 10 MiB`、`imports == 4`、`hof` コンパイル時間 `< 750 ms` であること
- [ ] Playground Codegen Preview のガイドおよび `#pg-cli-dialog` にスリム経路注記と選択中ターゲット＋`--dce-output` の CLI コマンドが表示されること（JA/EN 両対応）
- [ ] `verify_wasm_stubs_parity.py`、`verify_pages_site.py`、`test_proteus_codegen_preview_wasm_e2e`、`test_proteus_compiler_wasm_e2e`、`test_wasm_pipeline_parity_e2e`、`test_backend_dce_ratchet`、`test_playground_site_e2e`、および `./bootstrap.sh`（`stage2 == stage3`）・`bash .githooks/pre-commit`・`SKIP_STATIC_GATES=1 make test_fast`・`make test_verify_regression` がすべて 100% PASS すること
