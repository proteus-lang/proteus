---
ID: 1297
種別: Feature
優先度: High
ステータス: Open (In Progress)
---

# [FEAT/ENH] 最適化基盤 Phase O1: 6 大モノリス Pass の Nanopass / Picopass / Femtopass 物理分割・Pass 依存 DAG 厳格化（ゼロ挙動変更） (ID: 1297)

## 1. 概要 / Summary
[DSN-33-12](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md) が定める 4 階層アーキテクチャ（`Pipeline` / `Pass` / `Nanopass` / `Picopass`＋`femto`/`atto` 分離）を徹底するため、現在モノリス化している **6 大 Pass 群** を責務単位へ物理分割し、Pass 依存 DAG メタデータを厳格化する（**最適化基盤 Phase O1、ゼロ挙動変更リファクタリング**）。

### 現状ベースライン（2026-12-29 実測 / post-`#1311`）

| # | モノリス Pass 群 | 実測行数 | 主な既存エントリポイント | 分割後の責務構成（新規ファイルはバッククォート表記） |
|---|---|---|---|---|
| 1 | [050_cp0.scm](../../src/frontends/scheme/050_cp0.scm) | `2,590` 行 | `cp0-opt`, `cp0-inline-accessors`, `cp0-expr`, `cp0-optimize` | `src/frontends/scheme/048_inline.scm`（β簡約・インライン） / `src/frontends/scheme/049_loop_fusion.scm`（融合規則群 `define-picopass` 化） / 純粋 `050_cp0.scm`（`fuse-rules` のみ） |
| 2 | [080_annotator.scm](../../src/frontends/scheme/080_annotator.scm) + [090_rtyper.scm](../../src/frontends/scheme/090_rtyper.scm) | `1,887` + `1,343` 行 | `annotate-run-type-walk`, `cfa-monomorphize-all`, `annotate-all` / `rtyper-maybe-unroll-pure-int-body`, `rtyper-expr-scoped`, `rtyper-all` | `src/frontends/scheme/080a_absint_types.scm`（`femto`） / `src/frontends/scheme/080b_cfa_monomorph.scm` / `src/frontends/scheme/090a_rtyper_unbox.scm` / `src/frontends/scheme/090b_tail_unroll.scm` |
| 3 | [120_alias_escape.scm](../../src/frontends/scheme/120_alias_escape.scm) | `738` 行 | `escape-lattice`, `alias-escape-all`, `sra-all`（L434–725 に内包）, `alias-export-borrow-hints`（L726） | `src/frontends/scheme/120a_escape_analysis.scm`（`femto`） / `src/frontends/scheme/120b_stack_promotion.scm`（`pico`） / `src/frontends/scheme/121_sra.scm`（`pico`）※現時点で `121_sra.scm` は未作成 |
| 4 | [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm) | `2,533` 行 | `mir-ssa-licm-optimize`（L983）, `mir-ssa-sccp-optimize`（L1370）, `mir-ssa-gvn-optimize`（L1590）, `mir-ssa-adce-optimize`（L1779）, `mir-pco-optimize`（L2521）, `mir-ssa-loop-unswitch-bce-optimize`（L2527） | `src/lir/132c1_mir_sccp.scm` / `src/lir/132c2_mir_gvn.scm` / `src/lir/132c3_mir_licm.scm` / `src/lir/132c4_mir_loop_unswitch_bce.scm`（`mir-pco-optimize` 連携含む） / `src/lir/132c6_mir_adce.scm` ＋ `132c_mir_ssa_opts.scm` を共有 SSA ヘルパ・ファサードへ縮小 |
| 5 | [128_lir_branch_fusion.scm](../../src/lir/128_lir_branch_fusion.scm) + [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm) | `1,043` + `2,794` 行 | `lir-fuse-c99-branches-in-ir`, `lir-split-hot-cold-blocks`, `lir-fuse-branches` / `lir-inline-static-c99-functions`（L757）, Phase 17 Diamond Join & Intra-EBB Heap CSE, `lir-pco-optimize`（L1908）, Phase 28 Entry Stack-Slot Copy Dedup | `src/lir/128a_branch_fusion.scm`（`pico`） / `src/lir/128b_hot_cold_split.scm`（独立 Pass）、および `133d` の 5 責務ファイル化（インライナ / Diamond Join / EBB Heap CSE / PCO / Entry-slot Dedup） |
| 6 | [133c_lir_regalloc.scm](../../src/lir/133c_lir_regalloc.scm) + [143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) | `2,916` + `4,836` 行 | `lir-regalloc-global-callfree`, `lir-regalloc-cleanup-movs`, `lir-regalloc-fold-postinc-movs`, `lir-regalloc-fold-xmm-and-addr-ops`, `lir-linear-scan-allocate-ir` / `x86-fold-load-copy-test-insts`, `x86-fold-rotate64-insts`, `x86-elim-u64-f64-sign-check-insts`, `x86-fold-copy-test-jcc-insts`, `x86-fold-shift-or-chain-insts`, `x86-fold-shift-copy-alu-insts` 等 | 生存区間・干渉解析（`femto`）＋割付器コア＋局所畳み込み・窓規則（`pico` + `fuse-window-rules`）への分離 |

> [!NOTE]
> [pass_manager.scm](../../src/core/pass_manager.scm)（`2,832` 行）はすでに `parse-pass-descriptor-contract-opts`（`:requires` / `:preserves` / `:invalidates`）、`validate-pipeline-prerequisites-by-ids`、`validate-pipeline-continuity-by-ids`、および `auto-bisect-picopasses`（L2573）を備えている。本 Issue ではこれら既存基盤を全分割パスへ厳格配線し、`#1294` の事後チェッカー／Axiom 検証ブリッジと `#1310` のモジュールヘッダ SSOT 検査を前提とする。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-12 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
- 完了済み前提・連携基盤:
  - [Issue #1294 (IR 検証 Phase V2: MIR/LIR 事後チェッカー＆Axiom 自動検証ブリッジ)](./closed/1000-1499/1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)
  - [Issue #1295 (IR 検証 Phase V3: HIR 盲点の解消＆C99 sema 型付き AST / Self-SAST 監査)](./closed/1000-1499/1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)
  - [Issue #1310 (モジュールヘッダエクスポート静的検査＆SSOT 一本化)](./closed/1000-1499/1310-static-module-header-export-checker-and-ssot-unification.md)
  - [Issue #1311 (PCO 自動シール・コントラクト発行 E2E パイプライン)](./closed/1000-1499/1311-pco-auto-seal-contract-emission-e2e-pipeline.md)
  - [Issue #1312 (IR Mutation DAST MIR SSA 3-way オラクル＆CI 統合)](./closed/1000-1499/1312-ir-mutation-dast-mir-ssa-triple-oracle-and-ci-integration.md)
  - [Issue #1314 (テストビルドディレクトリ分離＆並列検証高速化)](./closed/1000-1499/1314-isolated-test-build-dirs-and-parallel-verification-speedup.md)
  - [Issue #1320 (コンパイラ衛生・PEG ReDoS Self-SAST ルールパック)](./closed/1000-1499/1320-compiler-hygiene-and-peg-redos-sast-rule-pack.md)
- 後続 Issue:
  - [Issue #1298 (Phase O2: MIR 有界 e-graph・C99 ローカル SRA・選択的 1-CFA)](./1298-opt-o2-mir-bounded-egraph-c99-sra-and-selective-1cfa.md)
  - [Issue #1299 (Phase O3: 静的一意性解析・GC 互換限定 FBIP・スコープリージョン推論)](./1299-opt-o3-static-uniqueness-fbip-and-region-inference.md)
  - [Issue #1300 (Phase O4: MIR 汎用ループ展開＆SLP 自動ベクトル化)](./1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)
  - [Issue #1301 (Phase O5: Graph Coloring・DAG 命令スケジューリング＆宣言的 Peephole)](./1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 既存ファイル（更新対象）
- [ ] [pass_manager.scm](../../src/core/pass_manager.scm)（`2,832` 行）
- [ ] [nanopass_meta.scm](../../src/core/nanopass_meta.scm)（`3,193` 行）
- [ ] [module_header.scm](../../src/core/module_header.scm)
- [ ] [c_driver_module_header.scm](../../src/core/c_driver_module_header.scm)
- [ ] [sources.mk](../../mk/sources.mk)（`FRONTEND_OPT_PASSES`, `LIR_CORE_PASSES`, `LIR_C99_OPT_PASSES`, `BACKEND_X86_PEEPHOLE_PASSES`, `WASM_*_SRCS`）
- [ ] [build.mk](../../mk/build.mk)（`module_manifest.scm` 整合）
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)（`lint_sexpr` 対象リスト整合）
- [ ] [050_cp0.scm](../../src/frontends/scheme/050_cp0.scm)
- [ ] [080_annotator.scm](../../src/frontends/scheme/080_annotator.scm)
- [ ] [090_rtyper.scm](../../src/frontends/scheme/090_rtyper.scm)
- [ ] [120_alias_escape.scm](../../src/frontends/scheme/120_alias_escape.scm)
- [ ] [128_lir_branch_fusion.scm](../../src/lir/128_lir_branch_fusion.scm)
- [ ] [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)
- [ ] [133c_lir_regalloc.scm](../../src/lir/133c_lir_regalloc.scm)
- [ ] [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm)
- [ ] [143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm)

### 新規分割予定モジュール（未作成）
- Frontend HIR: `src/frontends/scheme/048_inline.scm`, `src/frontends/scheme/049_loop_fusion.scm`, `src/frontends/scheme/080a_absint_types.scm`, `src/frontends/scheme/080b_cfa_monomorph.scm`, `src/frontends/scheme/090a_rtyper_unbox.scm`, `src/frontends/scheme/090b_tail_unroll.scm`, `src/frontends/scheme/120a_escape_analysis.scm`, `src/frontends/scheme/120b_stack_promotion.scm`, `src/frontends/scheme/121_sra.scm`
- MIR SSA: `src/lir/132c1_mir_sccp.scm`, `src/lir/132c2_mir_gvn.scm`, `src/lir/132c3_mir_licm.scm`, `src/lir/132c4_mir_loop_unswitch_bce.scm`, `src/lir/132c6_mir_adce.scm`
- LIR / C99 Opt: `src/lir/128a_branch_fusion.scm`, `src/lir/128b_hot_cold_split.scm`, および `src/lir/133d{1..5}_lir_c99_*.scm`（インライナ / Diamond Join / EBB Heap CSE / PCO / Entry-slot Dedup）
- Regalloc / x86 Peephole: `src/lir/133c1_regalloc_liveness.scm`, `src/lir/133c3_regalloc_folds.scm`, `src/backends/x86_64/143c{1..N}_x86_peephole_*.scm`

---

## 4. セキュリティ・信頼性・互換性リスク分析 / Security & Compatibility Analysis

| リスク / 脅威 | 影響 | 対策・検証ゲート |
|---|---|---|
| ロード順序・グローバル初期化ドリフト / モジュール境界破壊 | 未定義シンボル参照、Wasm ビルド欠落、重複エクスポートによるサイレント上書き | `make verify_module_headers`（`#1310` SSOT 0 重複・0 エラー）、`WASM_COMPILER_SRCS` / `WASM_CODEGEN_PREVIEW_SRCS` / `WASM_CC_SRCS` 境界維持、`make verify_wasm_stubs_parity` PASS |
| ゼロ挙動変更の逸脱（意味論・PCO 契約回帰） | Scheme / C99 生成コードの差分、PCO シール発行数低下、まれな誤コンパイル | 各 Phase 完了時に `make check_scheme_no_diff`（0 diff）、`make proof_check`（`pco-bce=3 pco-fuel=6` 維持）、`make test_c99_pco_e2e`（`pco-alias=1` 等維持）、`make test_ir_verify_parallel` PASS |
| 自家ホスト Scheme サブセット違反・無限ループ燃料欠落 | 3-stage ブートストラップ失敗、コンパイル時 DoS（CWE-400） | `make lint_sexpr`、`make verify_zero_gauche`、`make test_self_sast`（`#1320` `SAST-SELFHOST-008-FUEL`）、`./bootstrap.sh`（`stage2 == stage3`） |
| 大型 TU コンパイル時間・RSS 膨張 | C99 / CPython 大型 TU での予算超過（OOM / タイムアウト） | `make test_c99_large_tu_budget`、`make test_cpython_tu_budget` PASS |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1297-opt-o1-nanopass-picopass-decomposition`

各 Phase の末尾で必ず **ゼロ挙動変更**（`make check_scheme_no_diff` 0 diff + 該当単体テスト）を確認してから次 Phase へ進む。

1. **Phase 1 — Frontend HIR 3 モノリス分割（`050` / `080+090` / `120`）**:
   - `050_cp0.scm` からインライン・アクセス簡約を `048_inline.scm`、ループ/融合規則を `049_loop_fusion.scm`（`define-picopass`）へ抽出し、`050_cp0.scm` は `fuse-rules` ドライバ中心へ整理する。
   - `080_annotator.scm` を型抽象解釈 `080a_absint_types.scm`（`femto`）と CFA/単相化 `080b_cfa_monomorph.scm` へ、`090_rtyper.scm` をアンボックス `090a_rtyper_unbox.scm` と末尾展開 `090b_tail_unroll.scm` へ分離する。
   - `120_alias_escape.scm` から `escape-lattice` 等解析部を `120a_escape_analysis.scm`（`femto`）、スタック昇格部を `120b_stack_promotion.scm`（`pico`）、L434–725 の `sra-*` を `121_sra.scm`（`pico`）へ分離し、`alias-export-borrow-hints` 契約を維持する。
   - `#1295` の HIR 5 チェッカー（`verify-{cp0,lvn,rtyper,contify,alias-escape}-ast`）が全分割後も動作することを確認する。
2. **Phase 2 — MIR SSA `132c_mir_ssa_opts.scm` 5 分割**:
   - `mir-ssa-sccp-optimize` → `132c1_mir_sccp.scm`、`mir-ssa-gvn-optimize` → `132c2_mir_gvn.scm`、`mir-ssa-licm-optimize` → `132c3_mir_licm.scm`、`mir-ssa-loop-unswitch-bce-optimize`（＋`mir-pco-optimize` 連携）→ `132c4_mir_loop_unswitch_bce.scm`、`mir-ssa-adce-optimize` → `132c6_mir_adce.scm` へ抽出する。
   - 共有 SSA 構築・ドミネータ・φ 補助関数は `132c_mir_ssa_opts.scm` に残し、`132c5`（O4 ループ展開）・`132c7`（O4 SLP）・`132c0`（O2 e-graph）を差し込める番号体系を整える。
3. **Phase 3 — LIR 分岐融合＆C99 O2 最適化分割（`128` + `133d`）**:
   - `128_lir_branch_fusion.scm` を `128a_branch_fusion.scm`（`pico`）と `128b_hot_cold_split.scm`（`lir-split-hot-cold-blocks` 独立 Pass）へ分割する。
   - `133d_lir_c99_opt.scm` を Phase 2 インライナ・Phase 17 Diamond Join・Intra-EBB Heap CSE・`lir-pco-optimize`・Phase 28 Entry Stack-Slot Copy Dedup の 5 責務ファイルへ分割し、`#1311` の `pco-alias` / `c99-bce` 動作を不変に保つ。
4. **Phase 4 — レジスタ割付＆x86-64 Peephole 分割（`133c` + `143c`）**:
   - `133c_lir_regalloc.scm` から生存区間・干渉・`global-callfree` 解析（`femto`）と `cleanup-movs` / `fold-postinc-movs` / `fold-xmm-and-addr-ops` 局所畳み込み（`pico`）を分離し、O5 Graph Coloring（`133c2`）の差し込み口を整える。
   - `143c_x86_peephole_reg_mem.scm` の `4,836` 行を責務群（ロード/コピー畳み込み、ローテート/シフト連鎖、符号チェック除去、窓規則 `define-picopass` + `fuse-window-rules`）へ分割し、`#1294` の `*peephole-trace-bridge*` フックを保持する。
5. **Phase 5 — ビルド・モジュール境界・Wasm パリティ配線**:
   - [sources.mk](../../mk/sources.mk) の `FRONTEND_OPT_PASSES` / `LIR_CORE_PASSES` / `LIR_C99_OPT_PASSES` / `BACKEND_X86_PEEPHOLE_PASSES` にロード順厳守で新規モジュールを追加する。
   - [module_header.scm](../../src/core/module_header.scm) / [c_driver_module_header.scm](../../src/core/c_driver_module_header.scm) / [build.mk](../../mk/build.mk)（`module_manifest.scm`） / [test_compiler.mk](../../mk/test_compiler.mk)（`lint_sexpr`）を同期更新し、`WASM_COMPILER_BASE_SRCS` / `WASM_CODEGEN_PREVIEW_SRCS` / `WASM_CC_SRCS` 分離境界を維持する。
6. **Phase 6 — DAG 契約厳格化・Auto-Bisect・Axiom 事後検証接続**:
   - [pass_manager.scm](../../src/core/pass_manager.scm) で全分割パスに `:requires` / `:preserves` / `:invalidates` を完全記述し、`validate-pipeline-prerequisites-by-ids` / `validate-pipeline-continuity-by-ids` の違反検出テストを追加する。
   - `auto-bisect-picopasses`（L2573）を分割後の `define-picopass` 群へ接続し、合成欠陥ルール注入で最小再現ルールを特定できる検証テストと `#1294` 事後チェッカー接続を追加する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] 上記 6 大モノリス Pass 群が単一責務 Nanopass / `define-picopass` / `define-femtopass` 構成へ物理分割されること（原則として分割後各ユニット ~800–1,000 行目安、責務混在解消）
- [ ] `src/core/pass_manager.scm` の `:requires` / `:preserves` / `:invalidates` メタデータが全分割パスで完全記述され、DAG 整合性チェックおよび `auto-bisect-picopasses` 単体テストが PASS すること
- [ ] `make verify_module_headers`（0 errors）、`make verify_wasm_stubs_parity`、`make lint_sexpr`、`make verify_zero_gauche`、および `make test_self_sast` が PASS すること
- [ ] `make check_scheme_no_diff`（0 diff）、`make test_nanopass`、`make test_ir_verify_parallel`、`make proof_check`（`pco-bce=3 pco-fuel=6` 維持）、`make test_c99_pco_e2e`（`pco-alias=1` 維持）が PASS すること
- [ ] `make test_c99_large_tu_budget` および `make test_cpython_tu_budget` が PASS し、コンパイル時間・RSS の有意な退行がないこと
- [ ] `./bootstrap.sh`（3-stage 自己ホスティング `stage2 == stage3` ビット完全一致）が PASS すること
