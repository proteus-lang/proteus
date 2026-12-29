---
ID: 1301
種別: Feature
優先度: Medium
ステータス: Open (In Progress)
---

# [FEAT/ENH] 最適化基盤 Phase O5: 選択的 Graph Coloring レジスタ割付・基本ブロック DAG 命令スケジューリング＆宣言的 Peephole + Axiom 等価性完結 (ID: 1301)

## 1. 概要 / Summary
バックエンド層のコード品質を完成させるため、**選択的 Graph Coloring レジスタ割付**・**基本ブロック DAG 命令スケジューリング**・**宣言的 Picopass Peephole + 内蔵 Axiom 等価性保証** を導入する（**最適化基盤 Phase O5**）。

- **適応型レジスタ割付（[133c_lir_regalloc.scm](../../src/lir/133c_lir_regalloc.scm)＋`133c2_regalloc_coloring.scm`）**: `-O1` や干渉グラフ予算超過の大型関数では高速 Linear Scan を維持しつつ、`-O2` / ホット関数では **Chaitin-Briggs 干渉グラフ彩色** を選択適用し、ループ変数の Callee-saved ピン留め強化とスピル削減を図る（[Issue #1294](./closed/1000-1499/1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md) の `verify-regalloc-equivalence` / `verify-safepoint-stackmaps` で正当性保証）。
- **基本ブロック DAG 命令スケジューリング（`src/backends/x86_64/143e_x86_sched.scm`）**: 構造化 `L_asm_x86` 上でメモリバリア・`RFLAGS` 依存・`%inline-asm` Fail-Closed 境界を厳守した軽量リストスケジューリングを行い、レジスタ圧力を悪化させずにロード／ALU レイテンシを隠蔽する（将来 `153b_aarch64_sched.scm` へ再利用可能な DAG コア設計）。
- **宣言的 Picopass Peephole ＋ 内蔵 Axiom 等価性完結**: [143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) の残存定型窓規則の `define-picopass` + `fuse-window-rules` 化を完了させ、外部 Z3 非依存の内蔵 Axiom（[peephole_exhaustive_verifier.scm](../../src/core/verify/peephole_exhaustive_verifier.scm) + [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm) + Stage-3 トレースブリッジ）で数学的等価性を保証する。

### 現状ベースライン（2026-12-29 実測 / post-`#1311`）
- [133c_lir_regalloc.scm](../../src/lir/133c_lir_regalloc.scm)（`2,916` 行）: `lir-linear-scan-allocate-ir`, `lir-linear-scan-allocate-body-with-ctx`, `lir-regalloc-global-callfree` — 現状は Linear Scan のみ。
- [143d_x86_cfg_liveness.scm](../../src/backends/x86_64/143d_x86_cfg_liveness.scm)（`979` 行）: `x86-cfg-flags-dead-after?`, `x86-cfg-reg-dead-at-tail?`, `x86-cfg-slot-dead-after?`, `x86-cfg-make-opaque-sem` — CFG 生存・フラグ生存・スタックスロット生存・不透明命令 Fail-Closed 意味論がすでに稼働。
- [143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm)（`4,836` 行）＋ [143a_x86_peephole_rules.scm](../../src/backends/x86_64/143a_x86_peephole_rules.scm)（`1,553` 行）＋ [143_backend_x86_peephole.scm](../../src/backends/x86_64/143_backend_x86_peephole.scm)（`1,538` 行）: `#1294` の `*peephole-trace-bridge*` フック接続済み。
- [peephole_exhaustive_verifier.scm](../../src/core/verify/peephole_exhaustive_verifier.scm)（`799` 行）: `verify-peephole-rule-w`, `verify-all-registered-peephole-rules`, `rewrite-rule->smt2` および Stage-3 トレースブリッジパーサが稼働済み。
- [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm): 外部 Z3 非依存の内蔵ビットベクトルソルバが稼働済み。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-12 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ Axiom 統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 前提・連携 Issue:
  - [Issue #1297 (Phase O1: 6 大モノリス Pass の Nanopass / Picopass 分割)](./closed/1000-1499/1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)
  - [Issue #1300 (Phase O4: MIR 汎用ループ展開＆SLP 自動ベクトル化)](./closed/1000-1499/1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)
  - [Issue #1294 (IR 検証 Phase V2: MIR/LIR 事後チェッカー＆Axiom 自動検証ブリッジ)](./closed/1000-1499/1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)
  - [Issue #1296 (IR 検証 Phase V4: PCO ＆ IR Mutation DAST)](./closed/1000-1499/1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)
  - [Issue #1310 (モジュールヘッダエクスポート静的検査＆SSOT 一本化)](./closed/1000-1499/1310-static-module-header-export-checker-and-ssot-unification.md)
  - [Issue #1311 (PCO 自動シール・コントラクト発行 E2E パイプライン)](./closed/1000-1499/1311-pco-auto-seal-contract-emission-e2e-pipeline.md)
  - [Issue #1312 (IR Mutation DAST MIR SSA 3-way オラクル＆CI 統合)](./closed/1000-1499/1312-ir-mutation-dast-mir-ssa-triple-oracle-and-ci-integration.md)
  - [Issue #1314 (テストビルドディレクトリ分離＆並列検証高速化)](./closed/1000-1499/1314-isolated-test-build-dirs-and-parallel-verification-speedup.md)
  - [Issue #1320 (コンパイラ衛生・PEG ReDoS Self-SAST ルールパック)](./closed/1000-1499/1320-compiler-hygiene-and-peg-redos-sast-rule-pack.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 既存ファイル（更新対象）
- [ ] [133c_lir_regalloc.scm](../../src/lir/133c_lir_regalloc.scm)
- [ ] [143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm)
- [ ] [143a_x86_peephole_rules.scm](../../src/backends/x86_64/143a_x86_peephole_rules.scm)
- [ ] [143d_x86_cfg_liveness.scm](../../src/backends/x86_64/143d_x86_cfg_liveness.scm)
- [ ] [153_backend_aarch64_peephole.scm](../../src/backends/aarch64/153_backend_aarch64_peephole.scm)（将来拡張インタフェース整合）
- [ ] [peephole_exhaustive_verifier.scm](../../src/core/verify/peephole_exhaustive_verifier.scm)
- [ ] [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm)
- [ ] [pass_manager.scm](../../src/core/pass_manager.scm)
- [ ] [module_header.scm](../../src/core/module_header.scm)
- [ ] [sources.mk](../../mk/sources.mk)
- [ ] [tests/backend/](../../tests/backend/)
- [ ] [tests/lir/](../../tests/lir/)

### 新規予定モジュール（未作成）
- `src/lir/133c2_regalloc_coloring.scm`（予算制御付き Chaitin-Briggs 干渉グラフ彩色）
- `src/backends/x86_64/143e_x86_sched.scm`（基本ブロック内 DAG リストスケジューラ）

---

## 4. セキュリティ・正確性・リソース制約分析 / Security & Threat Analysis (CWE)

| CWE / リスク | 脅威ベクトル | 必須対策（Fail-Closed） |
|---|---|---|
| **CWE-400**（干渉グラフ二乗／三乗爆発） | 大型 TU（Lua / CPython 等）での干渉グラフ構築・彩色ループによるコンパイル時間／RSS 爆発 | `max-vregs`（例: `<= 128`）、`max-edges`（例: `<= 2048`）、`max-coloring-rounds`（例: `<= 4`）および `#1320` `SAST-SELFHOST-008-FUEL` 準拠の燃料上限を必須化。`-O1` および予算超過時は即座に Linear Scan へフォールバック |
| **CWE-758**（レジスタ割付の意味論破壊） | caller/callee-saved ABI 違反、GC セーフポイント生ルート欠落、スピルスロット衝突 | 全彩色関数で SysV AMD64 / AAPCS64 ABI 保存則・`verify-safepoint-stackmaps`・`verify-regalloc-equivalence`（`#1294`）を必須実行 |
| **CWE-362**（フラグ／メモリ順序ハザード） | DAG スケジューリングによる `RFLAGS` 定義・使用逆転、`mfence`/`lock`/アトミック/`volatile`/呼出/`%safepoint-poll`/`%inline-asm` を跨ぐ並べ替え、エイリアスメモリ順序入替 | [143d_x86_cfg_liveness.scm](../../src/backends/x86_64/143d_x86_cfg_liveness.scm) の `x86-cfg-make-opaque-sem` を活用して上記命令を厳格スケジューリングバリア扱い（Fail-Closed）。非重複証明のないメモリアクセスは再配置禁止 |
| **Peephole 等価性の健全性（Zero-Z3）** | フラグ生存中の命令置換による誤コンパイル | 移行する全 `define-picopass` 窓規則に `live-flags` 要件を明示し、[peephole_exhaustive_verifier.scm](../../src/core/verify/peephole_exhaustive_verifier.scm) ＋ [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm)（`make test_peephole_exhaustive`）で外部 Z3 非依存の等価性検証を必須化 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1301-opt-o5-coloring-sched-declarative-peephole`

1. **Phase 1 — 適応型 Chaitin-Briggs Graph Coloring（`src/lir/133c2_regalloc_coloring.scm`）**:
   - O1 分割後の生存区間・干渉解析（`femto`）を再利用し、simplify / 保守的 coalesce（George/Briggs）/ select / ループ深度重み付き spill を実装する。
   - [133c_lir_regalloc.scm](../../src/lir/133c_lir_regalloc.scm) に適応切替ディスパッチャ（`-O1`・予算超過は Linear Scan、`-O2` ホット／適合関数は Coloring）を組み込み、`#1294` の `verify-regalloc-equivalence` / `verify-safepoint-stackmaps` へ接続する。
2. **Phase 2 — 基本ブロック DAG 命令スケジューリング（`src/backends/x86_64/143e_x86_sched.scm`）**:
   - [143d_x86_cfg_liveness.scm](../../src/backends/x86_64/143d_x86_cfg_liveness.scm) のオペランド／フラグ／メモリ効果メタデータから構造化 `L_asm_x86` 基本ブロック内データ依存 DAG を構築する。
   - `%inline-asm`・呼出・`%safepoint-poll`・メモリフェンス・未証明エイリアスを厳格バリアとし、レジスタ圧力悪化上限付きでロード→使用レイテンシを隠蔽するクリティカルパス優先リストスケジューリングを実装する（将来 `153b_aarch64_sched.scm` 共通化を意識）。
3. **Phase 3 — 宣言的 Picopass Peephole 移行完結＆内蔵 Axiom 閉包**:
   - [143c_x86_peephole_reg_mem.scm](../../src/backends/x86_64/143c_x86_peephole_reg_mem.scm) / [143a_x86_peephole_rules.scm](../../src/backends/x86_64/143a_x86_peephole_rules.scm) の残存定型窓規則を `define-picopass` + `fuse-window-rules` へ移行する。
   - 全算術・ビット・フラグ保存窓規則を `verify-all-registered-peephole-rules` および Stage-3 トレースブリッジへ登録し、外部 Z3 非依存で検証完結させる。
4. **Phase 4 — 検証・ベンチマーク**:
   - スピル数削減測定・Lua 5.4.7 性能比較、DAG スケジューリングバリア負例テスト（`RFLAGS` / `%inline-asm` / メモリエイリアス / セーフポイント）を追加する。
   - `make test_peephole_exhaustive`、`make test_x86_peephole_cfg_failclosed`、`make test_ir_verify_parallel`、`make test_backend_4way_diff`、`make test_emi_csmith_diff`、`make test_lua_e2e`、`make test_c99_large_tu_budget`、`make test_cpython_tu_budget` を実行する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] 適応型 Graph Coloring がスピル削減を実測し、`#1294` 事後チェッカー（`verify-regalloc-equivalence` / `verify-safepoint-stackmaps`）を 100% PASS すること
- [ ] DAG 命令スケジューリングがバリア負例テスト（`RFLAGS` / `%inline-asm` / メモリエイリアス / セーフポイント）およびレイテンシ隠蔽テストを PASS すること
- [ ] 宣言的 Picopass Peephole 移行規則が `make test_peephole_exhaustive`（外部 Z3 非依存）および `make test_x86_peephole_cfg_failclosed` を PASS すること
- [ ] `make test_backend_4way_diff`、`make test_emi_csmith_diff`、`make test_ir_verify_parallel`、`make test_c99_large_tu_budget`、`make test_cpython_tu_budget`、`make test_lua_e2e` が PASS すること
- [ ] `make verify_module_headers`、`make verify_wasm_stubs_parity`、`make lint_sexpr`、`make test_self_sast`、`make check_scheme_no_diff`（0 diff）、および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
