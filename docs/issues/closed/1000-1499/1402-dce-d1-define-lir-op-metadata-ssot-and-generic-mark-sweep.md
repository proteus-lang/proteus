---
ID: 1402
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] DCE 次世代基盤 Phase D1: `define-lir-op` メタデータ SSOT 拡張（`:side-effect` / `:abi-resources`）＆ メタデータ駆動ジェネリック Mark-and-Sweep 統一 (ID: 1402)

## 1. 概要 / Summary
[DSN-33-15](../../../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md) §6 で定義した「3 層複合 DCE アーキテクチャ」の第 1 層（Layer 1）として、全 158 LIR 命令の宣言的メタデータ（`:reads` / `:writes` / `:side-effect` / `:flags-effect` / `:abi-resources`）を単一正本（SSOT）化し、重複している手書き分類テーブルをメタデータ駆動ジェネリック Mark-and-Sweep エンジンへ統一する。

### 現行コードベースの実態と構造的ギャップ
- [lir_semantics.scm](../../../../src/lir/lir_semantics.scm) は 158 件の `(define-lir-op ...)` を保持する（12 スロット `lir-op-spec` ベクタ：`:category`, `:syntax`, `:arity`, `:flags-effect`, `:writes`, `:clobbers`, `:mem-effect`, `:pure-eval`, `:summary`）が、**`:reads`・細粒度 `:side-effect`・`:abi-resources` を持っていない**。
- さらに [mk/sources.mk](../../../../mk/sources.mk) の `WASM_COMPILER_BASE_SRCS` / `WASM_CODEGEN_PREVIEW_SRCS` は Wasm サイズ予算のため 2,639 行の `lir_semantics.scm` を意図的に除外している。
- その結果、[132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm)（`%mir-inst-def-and-uses`）・[135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)（`%lir-dce-inst-liveness-info` / `%lir-dce-dse-insts-escape?`）・各バックエンドスキャナ（[180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm) / [160a_c_runtime_header.scm](../../../../src/backends/c/160a_c_runtime_header.scm) / [170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm)）に 150 行超の手書き `case`/`memq` 分類テーブルが分散重複している。

### 解決方針
Wasm スリムビルドへも無痛で同梱できる軽量 SSOT モジュール **`src/lir/lir_op_meta.scm`**（461 行・158 件のコンパクトな `(define-lir-op-meta ...)` 宣言・クエリ API・ジェネリック Mark-and-Sweep 基盤）を新設し、[lir_semantics.scm](../../../../src/lir/lir_semantics.scm) を `lir_op_meta.scm` からの直接継承＋15 スロット `lir-op-spec` 拡張へ統合する。その上で `132c` / `132c6` / `135` / `backend_driver` / `170` / `180` の重複分類テーブルを SSOT 照会へ置換し、[verify_backend_opcode_conformance.py](../../../../scripts/verify_backend_opcode_conformance.py) で 158 命令 1:1 バイジェクションを Fail-Closed 強制する。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-15 デッドコード除去（DCE）・出力ツリーシェイキング ＆ ランタイム特化設計書](../../../designs/DSN-33-15-proteus_dead_code_elimination_and_output_treeshaking_architecture.md)（§1, §6.2 Layer 1, §6.3 Phase D1）
  - [DSN-33-42 LIR 実行可能意味論・参照 VM（`<lir-vm>`）＆ 翻訳検証（TV）設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§2 `define-lir-op`）
- 関連クローズ済み Issue:
  - [Issue #989 (`%store` ライトバリア破壊契約・C99 ゲーティング)](../0500-0999/989-fix-scheme-lir-store-wb-clobber-metadata-and-c99-opt-gating.md)
  - [Issue #997 (実行可能 LIR 意味論 ＆ VM 翻訳検証)](../0500-0999/997-implement-executable-lir-semantics-and-per-pass-vm-translation-validation.md)
  - [Issue #1272 (LIR オペコード網羅契約ゲート)](./1272-backend-b0-fix-test-c-remainder-and-add-lir-opcode-conformance-gate.md)
  - [Issue #1308 (出力 DCE Phase 1)](./1308-backend-output-dce-phase1-lir-reachability-and-scheme-runtime-treeshake.md) / [Issue #1309 (出力 DCE Phase 2)](./1309-backend-output-dce-phase2-c99-and-asm-runtime-treeshake.md)
  - [Issue #1354 (Pass 135 有界不動点 DCE)](./1354-dce-phase3-fixpoint-iterative-lir-dce-and-dead-store-elim.md) / [Issue #1355 (全 5 バックエンド出力ラチェット)](./1355-dce-phase3-multi-backend-output-size-and-bb-count-ratchet.md)
  - [Issue #1401 (`DSN-33-15` / `DSN-33-45` SSOT 分離)](./1401-split-dsn-33-15-dce-and-dsn-33-45-sast-dast.md)
- 連携ロードマップ Issue:
  - [Issue #1403 (DCE Phase D2: 統一 `ProgramFacts` ＆ 依存グラフ)](../../1403-dce-d2-unified-program-facts-and-declarative-runtime-dep-graph.md)
  - [Issue #1404 (DCE Phase D3: 宣言的書換えルール ＆ 健全性検証)](../../1404-dce-d3-declarative-cfg-dse-rewrite-rules-and-soundness-verification.md)
  - [Issue #1405 (`proteus-codegen-preview.wasm` `7.5 MiB` 予算回復ダイエット)](../../1405-wasm-codegen-preview-size-diet-post-dce-phase3.md)

---

## 3. セキュリティ・脅威分析と安全性制約 / Security, Threat Model & Constraints
- **CWE-704 / CWE-758（Fail-Closed 未知命令・インライン ASM 保護）**: 未登録・不正形式オペコードおよび `%inline-asm` は `side-effect = 'barrier` かつ `abi-resources = *lir-abi-all-resources*` を返却。
- **CWE-190 / トラップ命令保存**: `%idiv` / `%udiv` / `%urem` / `%fdiv` / `%vdiv-f64x2` / `%raise` / `%c-unreachable` は `'trap`（非 `'pure`）として保護。
- **GC・ライトバリア破壊契約の保存（[Issue #989](../0500-0999/989-fix-scheme-lir-store-wb-clobber-metadata-and-c99-opt-gating.md)）**: `%store` / `%alloc` / `%managed-alloc` / `%safepoint-poll` の契約を維持。
- **Scheme コード生成不変性**: `make check_scheme_no_diff`（0 diff）および `./bootstrap.sh`（`stage2 == stage3`）。
- **セルフホスト Scheme 制約**: 固定アリティ、二項 `+` / `*`、レキシカル `set!` ゼロ、ゼロ Gauche / `(scheme bitwise)` 依存（純粋 `modulo` ハッシュ）。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lir_op_meta.scm](../../../../src/lir/lir_op_meta.scm)（新規：軽量 SSOT メタデータ表・クエリ API・ジェネリック Mark-and-Sweep 基盤）
- [x] [lir_semantics.scm](../../../../src/lir/lir_semantics.scm)（`lir-op-spec` 12→15 スロット拡張・`lir_op_meta.scm` 継承＆ドリフト検査）
- [x] [module_header.scm](../../../../src/core/module_header.scm)（新規 `lir-op-*` / `lir-dce-mark-sweep-*` / `backend-program-abi-resources` 公開）
- [x] [sources.mk](../../../../mk/sources.mk) / [build.mk](../../../../mk/build.mk) / [test_compiler.mk](../../../../mk/test_compiler.mk)
- [x] [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm)（`%mir-inst-def-and-uses` SSOT 駆動化）
- [x] [132c6_mir_adce.scm](../../../../src/lir/132c6_mir_adce.scm)（`braun-ssa-adce-blocks` → `lir-dce-mark-sweep-worklist` 統一）
- [x] [135_lir_dce.scm](../../../../src/lir/135_lir_dce.scm)（`%lir-dce-inst-liveness-info`・`%lir-dce-dse-insts-escape?` SSOT 駆動化）
- [x] [backend_driver.scm](../../../../src/backends/common/backend_driver.scm)（`backend-program-abi-resources` 共通集約ヘルパー追加）
- [x] [170_backend_wasm.scm](../../../../src/backends/wasm/170_backend_wasm.scm) / [180_backend_scheme.scm](../../../../src/backends/scheme/180_backend_scheme.scm)（既存 stale allowlist 原因の手書き判定を `lir_op_meta` 照会へ移行）
- [x] [verify_backend_opcode_conformance.py](../../../../scripts/verify_backend_opcode_conformance.py)（158 命令 1:1 バイジェクション＆安全性不変条件＋`--self-test` 6/6 負例）
- [x] [test_backend_opcode_conformance.scm](../../../../tests/backend/test_backend_opcode_conformance.scm)（Group 1 拡張）
- [x] [test_lir_op_meta_dce.scm](../../../../tests/lir/test_lir_op_meta_dce.scm)（新規単体テスト 32/32 PASS）
- [x] [spec_lir.md](../../../spec_lir.md)（`make generate_spec_lir` 同期検証）

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `src/lir/lir_op_meta.scm` に全 158 LIR 命令の `:reads` / `:writes` / `:side-effect` / `:flags-effect` / `:abi-resources` が定義され、`src/lir/lir_semantics.scm` と 1:1 一致すること
- [x] `python3 scripts/verify_backend_opcode_conformance.py` および `--self-test`（新規 3 負例含む 6/6）が 100% PASS すること
- [x] `132c` / `132c6` / `135` / `backend_driver` / `170` / `180` の重複分類テーブルが `lir_op_meta.scm` SSOT 照会・ジェネリック Mark-and-Sweep へ統一されていること
- [x] `tests/lir/test_lir_op_meta_dce.scm`（32/32）および `make test_backend_opcode_conformance` が 100% PASS すること
- [x] `make test_backend_dce_ratchet`（24/24 matrix + 5/5 preview Wasm + 13/13 semantic + 5/5 `--self-test`）が 100% PASS し、出力サイズ・BB 数が退行しないこと（※`build/proteus-codegen-preview.wasm` の `7.5 MiB` 予算超過 `8.15 MiB` は `#1349`–`#1354`/`#1386` 由来の既存課題であり、機能検証 7/7 グループ PASS・予算値未変更のままフォローアップ [Issue #1405](../../1405-wasm-codegen-preview-size-diet-post-dce-phase3.md) へ切り出し）
- [x] `bash .githooks/pre-commit`・`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff` = 0 diff）・`make test_backend_5way_diff`・`make test_verify_regression`（73/73）・`./bootstrap.sh`（`stage2 == stage3`）・`make -j4 jit cng vm` がすべて PASS すること

---

## 6. 検証結果サマリー / Verification Summary (2026-12-30)
- **3-Stage Bootstrap ＆ バイナリ不動点**:
  - `./bootstrap.sh`: **PASS**（全 14 モジュール・`proteus_kernel_stdlib.o`・`stage2-modular == stage3-modular` ビット完全一致、SHA-256 `7ab7ff76f58d8cf034f543437a809045df9a2e25853b097672b843af825edce4`、`14,321,264 B`）
  - `make -j4 jit cng vm`・`python3 scripts/verify_public_claims.py --sync`: **PASS**
- **品質ゲート・単体／回帰テスト**:
  - `bash .githooks/pre-commit`: **PASS**（`verify_zero_gauche`、`lint_sexpr` 752 files、`test_verify_module_headers` 17/17、`verify_md_links` 134 files / 0 errors、public claims PASS、pages static PASS）
  - `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff = 0 diff`）
  - `make test_backend_opcode_conformance`: **PASS**（158/158 `lir_op_meta ↔ lir_semantics` バイジェクション、全 5 バックエンド、`--self-test` 6/6）
  - `make test_lir_op_meta_dce`: **32/32 PASS**
  - `make test_lir_semantics`: **166/166 PASS**
  - `make test_lir_interpreter`: **82/82 PASS**
  - `make test_backend_dce_phase1` / `test_backend_dce_phase2` / `test_backend_dce_ratchet`: **PASS**（24/24 matrix + 5/5 preview + 13/13 semantic + 5/5 `--self-test`、`#1355` ベースラインとバイト完全一致）
  - `make test_backend_5way_diff`: **PASS**（5/5 self-test 含む）
  - `make test_verify_regression`: **73/73 PASS**
  - `tests/backend/test_proteus_codegen_preview_wasm_e2e.sh`: 機能検証 **7/7 グループ PASS**。`MAX_BYTES`（`7.5 MiB`）超過（`8,549,447 B`、`#1349`–`#1354`/`#1386` 由来；`lir_op_meta.scm` は 26 KB / `<0.9%`）は `MAX_BYTES` を緩めず [Issue #1405](../../1405-wasm-codegen-preview-size-diet-post-dce-phase3.md) で追跡。
