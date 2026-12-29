---
ID: 1301
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] 最適化基盤 Phase O5: 選択的 Graph Coloring レジスタ割付・基本ブロック DAG 命令スケジューリング＆宣言的 Peephole + Axiom 等価性完結 (ID: 1301)

## 1. 概要 / Summary
バックエンド層のコード品質を完成させるため、**選択的 Graph Coloring レジスタ割付**・**基本ブロック DAG 命令スケジューリング**・**宣言的 Picopass Peephole + 内蔵 Axiom 等価性保証** を導入した（**最適化基盤 Phase O5**）。

- **適応型レジスタ割付（[133c_lir_regalloc.scm](../../../../src/lir/133c_lir_regalloc.scm)＋[133c2_regalloc_coloring.scm](../../../../src/lir/133c2_regalloc_coloring.scm)）**: `-O1` や干渉グラフ予算超過の大型関数では高速 Linear Scan を維持しつつ、`-O2` / 適合 C99 関数では **Chaitin-Briggs 干渉グラフ彩色**（3-word 48-bit 厳密 CFG スロット生存解析・ループ深度重み `10^min(3, depth)`・保守的 Briggs/George コアレス・楽観的 Select・非干渉スロット間 Callee-saved 共有・拡張 10-XMM プール）を選択適用し、スピル削減と [Issue #1294](./1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md) の `verify-regalloc-equivalence` / `verify-safepoint-stackmaps` 100% 整合を達成した。
- **基本ブロック DAG 命令スケジューリング（[143e_x86_sched.scm](../../../../src/backends/x86_64/143e_x86_sched.scm)＋[153_backend_aarch64_peephole.scm](../../../../src/backends/aarch64/153_backend_aarch64_peephole.scm)）**: ターゲット非依存 DAG コア（`backend-dag-schedule-region` / `backend-dag-schedule-insts-with-desc`）と x86-64 特化（Pass 143d Allow-List 意味論接続）を実装し、`RFLAGS`/`CF`・`%raw-asm`/`%inline-asm`・呼出・`%safepoint-poll`・フェンス/アトミック・未証明エイリアスを厳格バリア（Fail-Closed）としつつレジスタ圧力上限付きでロード／ALU レイテンシを隠蔽した。AArch64 向け `aarch64-sched-make-descriptor` フックも整合・検証した。
- **宣言的 Picopass Peephole ＋ 内蔵 Axiom 等価性完結**: [143a_x86_peephole_rules.scm](../../../../src/backends/x86_64/143a_x86_peephole_rules.scm) / [143_backend_x86_peephole.scm](../../../../src/backends/x86_64/143_backend_x86_peephole.scm) に 12 規則群（Rules 21–32、`x86-peephole-c99-picopass`、`define-picopass` + `fuse-window-rules` + 143d `x86-cfg-flags-dead-tail?` ガード）を統合し、[peephole_exhaustive_verifier.scm](../../../../src/core/verify/peephole_exhaustive_verifier.scm)（`verify-peephole-rule-bv64` / `verify-all-registered-peephole-rules-axiom`）＋ [bv_solver.scm](../../../../src/axiom/equiv/bv_solver.scm)（外部 Z3 非依存 64-bit LRAT 検証）＋ [pass_manager.scm](../../../../src/core/pass_manager.scm) Stage-3 トレースブリッジ（`%asm-main` / `%asm-functions` 走査拡張）で全 34 件の登録規則を数学的に等価証明した。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-12 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ Axiom 統合設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 前提・連携 Issue:
  - [Issue #1297 (Phase O1: 6 大モノリス Pass の Nanopass / Picopass 分割)](./1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)
  - [Issue #1300 (Phase O4: MIR 汎用ループ展開＆SLP 自動ベクトル化)](./1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)
  - [Issue #1294 (IR 検証 Phase V2: MIR/LIR 事後チェッカー＆Axiom 自動検証ブリッジ)](./1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)
  - [Issue #1296 (IR 検証 Phase V4: PCO ＆ IR Mutation DAST)](./1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)
  - [Issue #1310 (モジュールヘッダエクスポート静的検査＆SSOT 一本化)](./1310-static-module-header-export-checker-and-ssot-unification.md)
  - [Issue #1311 (PCO 自動シール・コントラクト発行 E2E パイプライン)](./1311-pco-auto-seal-contract-emission-e2e-pipeline.md)
  - [Issue #1312 (IR Mutation DAST MIR SSA 3-way オラクル＆CI 統合)](./1312-ir-mutation-dast-mir-ssa-triple-oracle-and-ci-integration.md)
  - [Issue #1314 (テストビルドディレクトリ分離＆並列検証高速化)](./1314-isolated-test-build-dirs-and-parallel-verification-speedup.md)
  - [Issue #1320 (コンパイラ衛生・PEG ReDoS Self-SAST ルールパック)](./1320-compiler-hygiene-and-peg-redos-sast-rule-pack.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 更新ファイル
- [x] [133c_lir_regalloc.scm](../../../../src/lir/133c_lir_regalloc.scm)
- [x] [lir_verifier.scm](../../../../src/lir/lir_verifier.scm)
- [x] [143a_x86_peephole_rules.scm](../../../../src/backends/x86_64/143a_x86_peephole_rules.scm)
- [x] [143d_x86_cfg_liveness.scm](../../../../src/backends/x86_64/143d_x86_cfg_liveness.scm)
- [x] [143_backend_x86_peephole.scm](../../../../src/backends/x86_64/143_backend_x86_peephole.scm)
- [x] [153_backend_aarch64_peephole.scm](../../../../src/backends/aarch64/153_backend_aarch64_peephole.scm)
- [x] [peephole_exhaustive_verifier.scm](../../../../src/core/verify/peephole_exhaustive_verifier.scm)
- [x] [bv_solver.scm](../../../../src/axiom/equiv/bv_solver.scm)
- [x] [pass_manager.scm](../../../../src/core/pass_manager.scm)
- [x] [module_header.scm](../../../../src/core/module_header.scm)
- [x] [compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm)
- [x] [sources.mk](../../../../mk/sources.mk)
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile)
- [x] [test_peephole_exhaustive.scm](../../../../tests/lir/test_peephole_exhaustive.scm)

### 新規作成モジュール・テスト
- [x] [133c2_regalloc_coloring.scm](../../../../src/lir/133c2_regalloc_coloring.scm)（予算制御付き Chaitin-Briggs 干渉グラフ彩色）
- [x] [143e_x86_sched.scm](../../../../src/backends/x86_64/143e_x86_sched.scm)（基本ブロック内 DAG リストスケジューラ）
- [x] [test_opt_o5_coloring_sched_peephole.scm](../../../../tests/lir/test_opt_o5_coloring_sched_peephole.scm)（65 アサーション単体・負例・Axiom・AArch64 フック検証）
- [x] [test_c99_opt_o5_e2e.sh](../../../../tests/c99/test_c99_opt_o5_e2e.sh)（GCC -O2 4-way 一致＋スピル削減実測 E2E）

---

## 4. セキュリティ・正確性・リソース制約分析 / Security & Threat Analysis (CWE)

| CWE / リスク | 脅威ベクトル | 実装対策（Fail-Closed） |
|---|---|---|
| **CWE-400**（干渉グラフ二乗／三乗爆発） | 大型 TU（Lua / CPython 等）での干渉グラフ構築・彩色ループによるコンパイル時間／RSS 爆発 | `max-vregs <= 128`, `max-edges <= 2048`, `max-rounds <= 4`・`SAST-SELFHOST-008-FUEL` 準拠の燃料上限を必須化。`-O1` および予算超過時は即座に Linear Scan へフォールバック（`test_c99_large_tu_budget`・`test_cpython_tu_budget` PASS） |
| **CWE-758**（レジスタ割付の意味論破壊） | caller/callee-saved ABI 違反、GC セーフポイント生ルート欠落、スピルスロット衝突 | `verify-regalloc-equivalence` / `verify-safepoint-stackmaps`（`#1294`）へ `pass-133c2-regalloc-coloring` を接続し 100% PASS。セーフポイント含有関数では新規 callee-saved 退避挿入を禁止 |
| **CWE-362**（フラグ／メモリ順序ハザード） | DAG スケジューリングによる `RFLAGS`/`CF` 定義・使用逆転、`mfence`/`lock`/アトミック/`volatile`/呼出/`%safepoint-poll`/`%inline-asm` を跨ぐ並べ替え、エイリアスメモリ順序入替 | [143d_x86_cfg_liveness.scm](../../../../src/backends/x86_64/143d_x86_cfg_liveness.scm) の `x86-cfg-make-opaque-sem` と `inc`/`dec` の `CF` 依存保護により全バリアを Fail-Closed 固定。非重複証明のないメモリアクセスは再配置禁止 |
| **Peephole 等価性の健全性（Zero-Z3）** | フラグ生存中や 32-bit ゼロ拡張破壊の命令置換による誤コンパイル | 移行した全 `define-picopass` 窓規則に `x86-cfg-flags-dead-tail?`・64-bit レジスタ限定ガードを明示し、`verify-all-registered-peephole-rules-axiom`（W=4/W=8 網羅＋内蔵 64-bit LRAT BV ソルバ、外部 Z3 非依存）で全 34 規則を証明 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1301-opt-o5-coloring-sched-declarative-peephole`

1. **Phase 1 — 適応型 Chaitin-Briggs Graph Coloring（`133c2_regalloc_coloring.scm`）**: 完了。
2. **Phase 2 — 基本ブロック DAG 命令スケジューリング（`143e_x86_sched.scm` + `153_backend_aarch64_peephole.scm` 整合）**: 完了。
3. **Phase 3 — 宣言的 Picopass Peephole 移行完結＆内蔵 Axiom 閉包**: 完了。
4. **Phase 4 — 検証・ベンチマーク・5 大品質ゲート**: 完了。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 適応型 Graph Coloring がスピル削減を実測し、`#1294` 事後チェッカー（`verify-regalloc-equivalence` / `verify-safepoint-stackmaps`）を 100% PASS すること
- [x] DAG 命令スケジューリングがバリア負例テスト（`RFLAGS` / `%inline-asm` / メモリエイリアス / セーフポイント）およびレイテンシ隠蔽テストを PASS すること
- [x] 宣言的 Picopass Peephole 移行規則が `make test_peephole_exhaustive`（外部 Z3 非依存）および `make test_x86_peephole_cfg_failclosed` を PASS すること
- [x] `make test_backend_4way_diff`、`make test_emi_csmith_diff`、`make test_ir_verify_parallel`、`make test_c99_large_tu_budget`、`make test_cpython_tu_budget`、`make test_lua_e2e` が PASS すること
- [x] `make verify_module_headers`、`make verify_wasm_stubs_parity`、`make lint_sexpr`、`make test_self_sast`、`make check_scheme_no_diff`（0 diff）、および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること

---

## 7. 検証結果サマリー / Verification Summary (2026-12-29)
- `make test_opt_o5`: 単体・負例・Axiom・AArch64 共有フック **65/65 PASS**、C99 E2E 4-way GCC `-O2` ビット完全一致＋スタックスピル削減実測 **`95 -> 87` (`-8.4%`)**。
- `make test_peephole_exhaustive`: **24/24 PASS**（全 34 登録規則を外部 Z3 非依存で W=4/W=8 網羅＋64-bit 内蔵 Axiom LRAT BV 証明完了）。
- `make test_x86_peephole_cfg_failclosed`: **36/36 PASS**。
- `make test_backend_4way_diff`: **26/26 × 6 エンジン PASS**、`make test_emi_csmith_diff` **PASS**、`make test_ir_verify_parallel` **25/25 PASS**。
- `make test_c99_large_tu_budget` & `make test_cpython_tu_budget`: 全大型 TU 予算内 PASS（`Python/ceval.c`: 277 MB / 2,873 ms、`Parser/parser.c`: 501 MB / 5,932 ms）。
- `make test_lua_e2e`: 公式 Lua 5.4.7 `all.lua`（26 モジュール + 171 チェックポイント一致）**0.470 s vs GCC -O2 0.470 s (`1.00x`)**、`big.lua` **0.099 s vs GCC 0.103 s (`0.96x`)**。
- `make test_opt_o2` (`35/35`)、`test_opt_o3` (`50/50` + E2E)、`test_opt_o4` (`47/47` + E2E) **全 PASS**。
- Proteus 5 Quality Gates:
  - Gate 1–3: `verify_zero_gauche` / `lint_sexpr` (749 files) / `test_lint_sexpr` (29/29) / `verify_module_headers` (0 errors) / `verify_wasm_stubs_parity` / `test_self_sast` (169/169) / `self_sast` (0 violations) / `test_r7rs_traceability` (100%) / `check_scheme_no_diff` (**0 diff**) / `verify_md_links` / `.githooks/pre-commit` **全 PASS**。
  - Gate 4: `./bootstrap.sh` 3-Stage Fixed Point **`stage2-modular == stage3-modular`**（SHA-256: `69c255c824c06c4c35b718f4b00d702375149ac980928e940d6ab2524c968c1a`）＆ `verify_public_claims.py --sync` 同期完了。
  - Gate 5: `make -j4 jit cng vm proteus-cc && make test_fast && make test_verify_regression` (73/73) **全 PASS**。
