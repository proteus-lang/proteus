---
ID: 1403
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] DCE 次世代基盤 Phase D2: 抽象解釈による統一 `ProgramFacts` レコード導入 ＆ 全 5 バックエンド向けランタイム依存グラフのデータ駆動化 (ID: 1403)

## 1. 概要 / Summary
[DSN-33-15](../../../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md) §6 で定義した「3 層複合 DCE アーキテクチャ」の第 2 層（Layer 2）として、`%lir-program` に対して **1 回の走査** で算出する不変レコード `ProgramFacts` を導入し、全 5 バックエンドと Pass 135 の重複スキャン・アドホックな依存閉包実装を統一する。

### 現行コードベースの実態と構造的ギャップ
- [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm) は出力前に **7 回の個別全プログラム走査**（`%scheme-collect-gvars`・`%scheme-collect-read-gvars`・`%scheme-scan-features`（40 命令超の手書き FP/SIMD リスト）・`%scheme-analyze-mem-usage`・`%scheme-analyze-abi-state`・`scheme-collect-cc-usage`・`scheme-infer-entry-ret-mask`）を実行していた。
- [170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm) は独自の二重ループ `%wasm-program-uses-heap?` を保持していた。
- [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm) は [lir_op_meta.scm](../../../../src/lir/lir_op_meta.scm) の `lir-dce-mark-sweep-worklist`（`#1402`）や [backend_driver.scm](../../../../src/backends/common/backend_driver.scm) の `backend-treeshake-units` と別に独自の `%scheme-runtime-closure` BFS とハードコードされた `*scm-two64*` / `*scheme-bitop-cond-syms*` / `*scheme-inexact-libm-syms*` 振り分けを保持していた。

### 解決方針
[backend_driver.scm](../../../../src/backends/common/backend_driver.scm) に [lir_op_meta.scm](../../../../src/lir/lir_op_meta.scm)（`#1402`）を土台とした単一走査ファクト抽出器 `backend-analyze-program-facts`（不変レコード `program-facts`）を新設し、全 5 バックエンドが読み取り専用で共有消費する。あわせて `180a_scheme_runtime.scm` の閉包探索を `lir-dce-mark-sweep-worklist` と宣言的ランタイムユニット種別タグへ統一する。重複走査・重複リスト削減により、`bin/proteus-boot` は **`-7,976 B`** 軽量化され、`build/proteus-codegen-preview.wasm`（[Issue #1405](../../1405-wasm-codegen-preview-size-diet-post-dce-phase3.md)）への増加も `+277 B (+0.0032%)` に抑制した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-15 デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](../../../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)（§3, §6.2 Layer 2, §6.3 Phase D2）
  - [DSN-33-13 型付き機械語 LIR ＆ マルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-41 継続的性能評価・ベンチマーク ＆ サイズ／RSS 回帰監視基盤設計書](../../../designs/DSN-33-41-proteus_ilisp_aot_jit_continuous_benchmarking_framework.md)
  - [Issue #1308 (出力 DCE Phase 1)](./1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md) / [Issue #1309 (出力 DCE Phase 2)](./1309-backend-output-dce-phase2-c99-and-asm-runtime-treeshake.md)
  - [Issue #1349 (定数・範囲スローパス除去)](./1349-dce-phase3-const-range-slowpath-pruning-in-lir.md)〜[Issue #1355 (全 5 バックエンド出力ラチェット)](./1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)
- 前提 Issue:
  - [Issue #1402 (DCE Phase D1: `lir_op_meta.scm` SSOT ＆ Mark-and-Sweep 統一)](./1402-dce-d1-define-lir-op-metadata-ssot-and-generic-mark-sweep.md)
- 連携 Issue:
  - [Issue #1404 (DCE Phase D3: 宣言的書換えルール ＆ 健全性検証)](../../1404-dce-d3-declarative-cfg-dse-rewrite-rules-and-soundness-verification.md)
  - [Issue #1405 (`proteus-codegen-preview.wasm` `7.5 MiB` 予算回復ダイエット)](../../1405-wasm-codegen-preview-size-diet-post-dce-phase3.md)

---

## 3. セキュリティ・脅威分析と安全性制約 / Security, Threat Model & Constraints
- **CWE-704 / CWE-758（Fail-Closed `has-asm?` マスタースイッチ）**:
  - `top-asm` または `%inline-asm` が存在する場合、`pf-uses-mem?` / `pf-uses-heap?` / `pf-uses-sp?` / `pf-uses-tls?` / `pf-uses-fregs?` / `pf-uses-flags?` をすべて `#t`、`pf-write-only-gvars` を `'()`、`pf-abi-resources` を `*lir-abi-all-resources*`、エントリ戻り値タグマスクを `31`（保守的全体）へ倒す。
- **CWE-20（未知外部呼び出しの保守判定）**:
  - `fn-syms` / `__proteus_slow_*` / スカラー安全 allowlist 外の `%direct-call` は `uses-mem?` / `uses-heap?` / `uses-sp?` = `#t` とする。`qsort` / `bsearch` / `setjmp` / `longjmp` 系は `fregs` / `flags` = `#t`・`remap-ok?` = `#f` を強制する。
- **AST 非破壊・不変性**:
  - `ProgramFacts` は読み取り専用レコードとし、`%lir-program` を一切書き換えない。`make check_scheme_no_diff`（0 diff）および `./bootstrap.sh`（`stage2 == stage3`）を維持する。
- **セルフホスト Scheme 制約 ＆ Wasm スリム互換**:
  - 固定アリティ定義、二項 `+` / `*`、レキシカル `set!` ゼロ、内部 `define` ゼロ、第一級 `car` / `cdr` ゼロ、ゼロ Gauche / `(scheme bitwise)` 依存（`make lint_sexpr`, `make verify_zero_gauche`）。`backend_driver.scm` は `WASM_CODEGEN_PREVIEW_SRCS` に同梱されるため軽量に保つ。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [backend_driver.scm](../../../../src/backends/common/backend_driver.scm)（`make-program-facts`, `program-facts?`, `pf-*`, `backend-pf-has-unknown-direct-call?`, `backend-pf-mem-usage`, 単一走査 `backend-analyze-program-facts`, `backend-program-abi-resources` / `backend-program-has-asm?` 委譲、`%bd-pf-fpr-sym?` 前方一致化）
- [x] [module_header.scm](../../../../src/core/module_header.scm)（`program-facts` 関連 21 シンボルエクスポート）
- [x] [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm) / [180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm) / [180c_scheme_high.scm](../../../../src/backends/scheme/180c_scheme_high.scm) / [180d_scheme_lib.scm](../../../../src/backends/scheme/180d_scheme_lib.scm)（重複スキャン撤去・`%scheme-opnd-has-fpr?` / `scheme-collect-cc-usage` / `%scheme-str-starts-with-slow?` 撤去・`lir-dce-mark-sweep-worklist` と宣言的 `'core-const`/`'cond-both`/`'cond-else`/`'body` タグ統一）
- [x] [170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)（`%wasm-program-uses-heap?` の `ProgramFacts` 消費化、`%wasm-opnd-has-hp-reg?` / `%wasm-str-starts-with-slow?` 撤去）
- [x] [160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)（`pf-has-asm?` 連携）
- [x] [140_backend_x86_64.scm](../../../../src/backends/x86_64/140_backend_x86_64.scm)（`pf-has-asm?` 連携）
- [x] [150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm)（`pf-has-asm?` 連携）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) ＆ [test_program_facts_and_dep_graph.scm](../../../../tests/backend/test_program_facts_and_dep_graph.scm)（新規単体テスト 41 アサーション）

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1403-dce-d2-unified-program-facts-and-declarative-runtime-dep-graph`

1. **`ProgramFacts` 不変レコードと単一走査抽出器（[backend_driver.scm](../../../../src/backends/common/backend_driver.scm)）**:
   - 17 スロットベクタ `program-facts`（タグ `'program-facts`）を定義：`pf-has-asm?`, `pf-abi-resources`, `pf-all-gvars`, `pf-read-gvars`, `pf-write-only-gvars`, `pf-uses-mem?`, `pf-uses-heap?`, `pf-uses-sp?`, `pf-uses-tls?`, `pf-uses-fregs?`, `pf-uses-flags?`, `pf-cc-uses`（`(list fcmp? cc-count used-ccs)`）, `pf-features`（`(list fp? libm? setjmp? libc? exn? bitop?)`）, `pf-direct-callees`, `pf-foreign-callees`, `pf-intrinsic-mem-flags`。
   - フラット 21 スロット状態ベクタ `st` による単一走査 `backend-analyze-program-facts` で `main` と全 `functions` を **1 回のみ走査** し、`lir_op_meta.scm` 照会で全フィールドを同時構築する。`module_header.scm` に全 21 公開シンボルを追加する。
2. **Scheme バックエンド重複スキャンの統合（[180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm), `180c`, `180d`）**:
   - `%scheme-collect-gvars`・`%scheme-collect-read-gvars`・`%scheme-scan-features`（55 命令の手書き FP/SIMD リスト撤去）・`%scheme-analyze-mem-usage`・`%scheme-opnd-has-fpr?`・`scheme-collect-cc-usage`・`%scheme-str-starts-with-slow?` を撤去し、`ProgramFacts` からの読み取り専用参照へ置換。`%scheme-analyze-abi-state` も `pf-uses-fregs?`/`pf-uses-flags?` を再利用し、`remap-ok? = #f` 時は O(1) で即返却する。
3. **ランタイム依存グラフのデータ駆動化（[180a_scheme_runtime.scm](../../../../src/backends/scheme/180a_scheme_runtime.scm)）**:
   - `%scheme-runtime-closure` の独自 BFS ループを `lir-dce-mark-sweep-worklist`（[lir_op_meta.scm](../../../../src/lir/lir_op_meta.scm)）へ統一。
   - ハードコードされていた定数リスト（`(*scm-two64* ...)`）および条件ビット演算判定（`*scheme-bitop-cond-syms*`）を宣言的ユニット種別タグ（`'core-const` / `'cond-both` / `'cond-else` / `'body`）へ統一し、`scheme-emit-treeshaken-entries!` を単一 `emit-mode!` ディスパッチへ集約。
4. **他 4 バックエンドの `ProgramFacts` 共有消費化**:
   - [170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm) の `%wasm-program-uses-heap?` を `backend-pf-mem-usage` 参照へ置換（`gc-mode`・安全コール allowlist の Fail-Closed 契約を保持）。
   - [160_backend_c.scm](../../../../src/backends/c/160_backend_c.scm)・[140_backend_x86_64.scm](../../../../src/backends/x86_64/140_backend_x86_64.scm)・[150_backend_aarch64.scm](../../../../src/backends/aarch64/150_backend_aarch64.scm) の `has-asm?` 判定を `pf-has-asm?` 経由に統一。
5. **単体テスト ＆ 段階検証**:
   - 新規 [test_program_facts_and_dep_graph.scm](../../../../tests/backend/test_program_facts_and_dep_graph.scm) で pure-int / FP・SIMD・`libm` / TLS・Write-Only グローバル / 未知外部呼出・スカラー allowlist / `%inline-asm`・`top-asm` Fail-Closed / 宣言的ランタイム閉包（サイクル停止含む）を検証。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `backend-analyze-program-facts` により `ProgramFacts` が 1 回の走査で構築され、`module_header.scm` に公開されていること
- [x] `180_backend_scheme.scm` の重複スキャンおよび `170_backend_wasm.scm` の手動ヒープ走査が `ProgramFacts` 消費へ置換され、`180a_scheme_runtime.scm` の閉包探索が `lir-dce-mark-sweep-worklist` と宣言的ユニット属性へ統一されていること
- [x] [test_program_facts_and_dep_graph.scm](../../../../tests/backend/test_program_facts_and_dep_graph.scm)（41/41）および `make test_backend_opcode_conformance`（11/11・158/158 バイジェクション）が 100% PASS すること
- [x] `make test_backend_dce_ratchet`（24/24 matrix + 5/5 preview + 13/13 semantic + 5/5 `--self-test`）が 100% PASS し、全出力サイズ・BB 数が退行していないこと（`build/proteus-codegen-preview.wasm` は `8,549,724 B`、対 `#1402` `+277 B / +0.0032%`、`7.5 MiB` 予算回復は [`#1405`](../../1405-wasm-codegen-preview-size-diet-post-dce-phase3.md) で継続）
- [x] `bash .githooks/pre-commit`・`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff = 0 diff`）・`make test_backend_5way_diff`・`make test_verify_regression`（73/73）・`./bootstrap.sh`（`stage2 == stage3`）+ `make -j4 jit cng vm` がすべて PASS すること

---

## 7. 検証結果 / Verification Summary
- **3-Stage セルフホスト不動点 (`./bootstrap.sh && make -j4 jit cng vm`)**: PASS (`stage2 == stage3` ビット完全一致)
  - `bin/proteus-boot`: **`14,313,288 B`**（対 `#1402` `14,321,264 B` から **`-7,976 B` 軽量化**）
  - SHA-256: `a65976323f868abd0a02202c853674d29e763f1b24e9dbdf0bf2cd8a0abb3200`（`verify_public_claims.py --sync` 同期済み）
- **Pre-Commit ゲート (`bash .githooks/pre-commit`)**: PASS（`lint_sexpr` 753/753、`verify_module_headers` 0 errors、`test_verify_module_headers` 17/17、`verify_zero_gauche` PASS、`verify_md_links` 134 files / 0 errors、`verify_public_claims` PASS）
- **新規・関連単体テスト**:
  - `make test_program_facts_and_dep_graph`: **41/41 PASS**
  - `make test_lir_op_meta_dce`: **32/32 PASS**
  - `make test_backend_opcode_conformance`: **11/11 PASS**（158/158 SSOT バイジェクション、全 5 バックエンド適合）
- **回帰・DCE ラチェット**:
  - `SKIP_STATIC_GATES=1 make test_fast`: PASS（`check_scheme_no_diff: 0 diff lines across 2 Scheme suites (baseline=6a72589)`、39/39 Nanopass、159/159 Per-Pass、1,101 passed）
  - `make test_backend_dce_phase1`: **PASS=62 FAIL=0**
  - `make test_backend_dce_phase2`: **59/59 PASS**
  - `make test_backend_dce_ratchet`: **24/24 matrix + 5/5 preview + 13/13 semantic + 5/5 self-test PASS**（`preview/scheme` `13,870 → 1,543 B (-88.9%)`, `preview/scheme-high` `5,734 → 1,485 B (-74.1%)`, `preview/c` `45,299 → 5,798 B (-87.2%)`, `preview/x86-64` `126,912 → 29,140 B (-77.0%)`, `preview/aarch64` `17,553 → 1,829 B (-89.6%)`）
  - `make test_backend_5way_diff`: **27 cases + self-test 5/5 PASS**
  - `make test_verify_regression`: **73/73 PASS**
- **Wasm プレビューサイズ (`make wasm-codegen-preview`)**:
  - `build/proteus-codegen-preview.wasm`: **`8,549,724 B`**（対 `#1402` `8,549,447 B`: `+277 B / +0.0032%`。`case`/インライン化ピーク `8,563,653 B` から `-13,929 B` 回収。既存の `7.5 MiB` 予算回復ダイエットは [Issue #1405](../../1405-wasm-codegen-preview-size-diet-post-dce-phase3.md) で継続）
