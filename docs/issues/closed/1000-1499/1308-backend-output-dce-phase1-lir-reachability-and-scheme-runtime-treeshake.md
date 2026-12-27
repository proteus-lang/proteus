---
ID: 1308
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-27
---

# [FEAT/ENH] バックエンド出力デッドコード除去（--dce-output）Phase 1: 共通 LIR 到達可能性 DCE パス・R7RS Scheme 細粒度ランタイム Tree-Shaking ＆ Playground UI トグル (ID: 1308)

## 1. 概要 / Summary
ELF64 / Wasm32 の最終ネイティブバイナリではすでにリンカ層の `--gc-sections` が稼働している一方、バックエンドが出力するソース／テキスト（`--target=scheme` / `scheme-high` / `scheme-lib` / `c` / `.s`）には未到達 LIR 関数・静的データ・基本ブロックおよび未使用の R7RS Scheme ランタイム補助関数（約 35〜45 個）が残っていた。

Phase 1 ではオプトイン CLI オプション `--dce-output`（および `--no-dce-output`）を導入し、以下を実装・検証完了した。

1. **Layer A（共通 LIR 到達可能性 DCE パス）**: 新規 [135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm) に `O(V + E)` ワークリスト BFS による関数間・静的データ・`(reloc ...)`・文字列・`stackmaps`・関数内 CFG 到達可能性 DCE を実装。`060_lvn.scm` の 0 引数ループ CSE に安全な純粋関数型キュー BFS とし、フラット `(%block lbl (params...))` ヘッダに対応。`top-asm` / `%inline-asm` 存在時は Fail-Closed に全保持し、オーバーフロー／型検査の Slow-path は削除しない。
2. **Layer B（R7RS Scheme 細粒度ランタイム Tree-Shaking）**: [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm) に SSOT（文字列重複ゼロ）のトップレベルフォーム分割器・`\n` 対応線形トークン走査器・`cond-expand` 依存閉包エミッタを実装し、[180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm)（スカラ専用 `scm-decode-value` 最適化含む）・[180c_scheme_high.scm](../../../../src/backends/scheme/180c_scheme_high.scm)・[180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm) へ統合。
3. **CLI ＆ Playground UI トグル対応**: [driver.scm](../../../../src/driver/driver.scm)・[c_driver.scm](../../../../src/driver/c_driver.scm) に `--dce-output` / `--no-dce-output` を追加し、[wasm_codegen_preview_main.scm](../../../../src/driver/wasm_codegen_preview_main.scm)（CWE-20 検証付き `#!dce=<0|1>`）・[playground-worker.js](../../../../site/playground-worker.js)・[playground.html](../../../../site/playground.html)・[playground.js](../../../../site/playground.js)（CSP 準拠 `#pg-codegen-dce` トグル）へ統合。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-12 パイプライン＆Nanopass/Picopass DAG 設計書](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-13 型付き機械語 LIR とマルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [Issue #1285 (Scheme Backend Phase S1)](./1285-scheme-backend-s1-full-120-opcodes-c99-compat-and-polyglot.md)
  - [Issue #1287 (Scheme Backend Phase S3 / Playground Preview)](./1287-scheme-backend-s3-high-level-mode-and-playground-preview.md)
  - [Issue #1289 (Scheme Backend Phase S1.5 / --target=scheme-lib)](./1289-scheme-backend-s15-scheme-lib-idiomatic-facade-and-isolated-arena.md)
  - [Issue #1307 (Playground R7RS Scheme バックエンド VM 実行修正)](./1307-scheme-backend-runtime-io-vm-execution-and-playground-run-ui.md)
  - [Issue #1309 (Phase 2: C99 ランタイムヘッダ＆x86-64/AArch64 スタブ Tree-Shaking)](../../1309-backend-output-dce-phase2-c99-and-asm-runtime-treeshake.md)

---

## 3. セキュリティ・脅威分析と安全性制約 / Security & Threat Model
- **CWE-20**: `#!dce=<0|1>` は `"0"` / `"1"` のみ受理し不正値は `"unsupported dce mode (CWE-20)"` で Fail-Closed（`playground-worker.js` は boolean `msg.dce === true` のみ変換）。
- **CWE-79 / CWE-94**: `#pg-codegen-dce` は `textContent` / `aria-pressed` のみ（`innerHTML` ゼロ、CSP 厳守）。ランタイム依存表は既存静的定義の SSOT 抽出のみ。
- **Fail-Closed ルート保持 & Slow-path 非削除**: `top-asm` / `%inline-asm` 混在時は Layer A を全保持。`--module-mode` / `-c` / `--shared` / `obj`・`c-export-specs`・`weak`/`alias`・`(reloc ...)`・`stackmaps`・`qsort` コールバック・オーバーフロー Slow-path を確実に保持。
- **CWE-400**: Layer A / Layer B ともに `O(V + E)` / 線形走査、`string->symbol` 変換は 256 文字以下に制限。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)（新規）
- [x] [module_header.scm](../../../../src/core/module_header.scm)
- [x] [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)
- [x] [sources.mk](../../../../mk/sources.mk)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm)
- [x] [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm)
- [x] [180c_scheme_high.scm](../../../../src/backends/scheme/180c_scheme_high.scm)
- [x] [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm)
- [x] [driver.scm](../../../../src/driver/driver.scm)
- [x] [c_driver.scm](../../../../src/driver/c_driver.scm)
- [x] [wasm_codegen_preview_main.scm](../../../../src/driver/wasm_codegen_preview_main.scm)
- [x] [playground.html](../../../../site/playground.html)
- [x] [playground.js](../../../../site/playground.js)
- [x] [playground-worker.js](../../../../site/playground-worker.js)
- [x] [test_backend_dce_phase1.sh](../../../../tests/backend/test_backend_dce_phase1.sh)（新規）
- [x] [test_proteus_codegen_preview_wasm_e2e.sh](../../../../tests/backend/test_proteus_codegen_preview_wasm_e2e.sh)
- [x] [test_playground_site_e2e.sh](../../../../tests/backend/test_playground_site_e2e.sh)

---

## 5. 実装中に発見・修正した不具合 / Bugs Found & Fixed
1. **LVN による 0 引数ループ内 `queue-box` / `live-box` CSE 破損**: `135_lir_dce.scm` および `180a_scheme_runtime.scm` の 0 引数 `(let bfs () ...)` で `(car queue-box)` が `(set-car! queue-box ...)` 越しにキャッシュされていたため、純粋関数型キュー引数 `(let bfs ((q ...)) ...)` へ全面置換した。
2. **フラット `(%block lbl (params...))` ヘッダ分割の補正**: `%block` の後続命令が兄弟要素として並ぶ LIR 表現に合わせ、`%lir-dce-split-blocks-safe` で `%block` を `%label` と同等に開始境界として扱うよう修正した。
3. **`%scheme-join-lines` の `write-char` 出力先不整合**: `proteus-boot` カーネル上で `(write-char #\newline out)` が標準出力へ 953 個の空行を漏らしていたため、平衡 `string-append` 結合へ置換した。

---

## 6. 完了条件・検証結果 / Success Criteria (DoD)
- [x] `--dce-output` OFF 時に `make check_scheme_no_diff` が `0 diff`（`baseline=7ff7fa7`）
- [x] `make test_backend_dce_phase1` が全件 PASS（**`62/62 PASS`**）
  - `min_add` ランタイムヘッダ: `12,319 B -> 2,186 B` (**`-82.3%`**、`proteus-vm` / `gosh -r7` / `guile --r7rs` / `chibi-scheme` 全一致)
  - `fib_io`: ランタイムヘッダ `12,318 B -> 8,811 B` (**`-28.5%`**)、全体 `22,715 B -> 16,429 B` (**`-27.7%`**)、未使用ヘルパ 13 種＆`dead_unused_fn` 除去、全 4 処理系一致
  - `fib_pure` (`--target=scheme-high`): `11,833 B -> 10,526 B`、全 4 処理系一致
  - `scheme-lib`: `22,945 B -> 9,619 B` (**`-58.1%`**)、`unused_static_helper`＆`scm-idiv64` 除去、全 5 処理系（`proteus-vm` / `proteus-cng` / `gosh -r7` / `guile --r7rs` / `chibi-scheme`）一致
  - Layer A LIR DCE: `scheme` / `c` / `x86-64` / `aarch64` すべてで未到達関数・未到達 CFG ブロック・未使用文字列を除去
  - Fail-Closed 負例全 PASS（`qsort` コールバック、静的 `(reloc ...)` テーブル、`-c` / `--shared` 公開シンボル、`%inline-asm` 全保持、オーバーフロー Slow-path 保持）
- [x] `test_scheme_backend_s0` (`17/17 + 36/36`) / `s1` (`17/17 + 42/42`) / `s15` (`21/21 + 39/39`) / `s2` (`66/66`) / `s3` (`22/22 + 67/67`) / `test_backend_5way_diff` (`5/5` 自己テスト＋全件) / `test_verify_regression` (`73/73`) PASS
- [x] `test_proteus_codegen_preview_wasm_e2e` (**`7/7 PASS`**, `proteus-codegen-preview.wasm = 7,382,844 B` / `7.04 MiB < 7.50 MiB`, `imports=4`, `#!dce=1 scheme: 20,962 -> 17,362 B (-17.2%)`, `scheme-high: 21,053 -> 17,453 B (-17.1%)`, `#!dce=bad CWE-20` 拒否) および `test_playground_site_e2e` (**`4/4 PASS`**, DOM `209/209`, HTTP 200 × `25`) PASS
- [x] `verify_wasm_stubs_parity` / `verify_zero_gauche` / `lint_sexpr` (`699` ファイル) / `test_lint_sexpr` (`27/27`) / `test_r7rs_traceability` (`200 .sld`) / `verify_public_claims --sync` / `bash .githooks/pre-commit` PASS
- [x] `JOBS=2 ./bootstrap.sh` (`stage2 == stage3` SHA-256 `13f115e04837d3da5e64420386bc8828684cf492a588664c4ea063f6e4d6c2f9`, `bin/proteus-boot = 12,203,352 B`) および `make -j2 jit cng vm proteus-cc` PASS
