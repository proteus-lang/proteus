---
ID: 1298
種別: Feature
優先度: High
ステータス: Closed
完了日: 2026-12-29
---

# [FEAT/ENH] 最適化基盤 Phase O2: MIR 有界基本ブロック e-graph（等式飽和）・C99 ローカル構造体 SRA・MIR 共通インライン＆選択的 1-CFA (ID: 1298)

## 1. 概要 / Summary
Phase O1（[Issue #1297](./1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)）で整備した単一責務 Nanopass 基盤の上に、**Phase Ordering 問題の根本解決とデータ表現最適化** を担う 3 つの高 ROI アルゴリズムを導入した（**最適化基盤 Phase O2**）。

- **有界基本ブロック e-graph（`src/lir/132c0_mir_egraph.scm`）**: [normalize.scm](../../../../src/axiom/equiv/normalize.scm)（`419` 行）の Hash-Consing DAG 設計を応用し、`L_mir_ssa` 基本ブロック内の純粋算術・ビット演算 DAG に等式飽和とコスト最小抽出を適用した。ノード数・e-class 数・反復回数・燃料に厳格な上限（CWE-400 防御）を設け、全定義非トラップ整数／ビット演算のみに限定して `%poison`/`%ub` を保存する。
- **C99 ローカル構造体 SRA（`src/lir/132b2_c99_sra.scm`）**: [132b_c99_mem2reg.scm](../../../../src/lir/132b_c99_mem2reg.scm) の Fail-Closed エスケープ／オーバーラップ解析と連携し、非エスケープの C99 ローカル `struct` スカラーフィールドを直線基本ブロック畳み込み＋ホットリーフループ向け scratch / callee-saved レジスタへ昇格する。`run-c99-o2-fixpoint-pipeline` の `post2` 後（デッドゼロ初期化ストア・局所ベースポインタ畳み込み完了後）に配置し、`loop_struct` のホットループ内 `[rsp - ...]` 命令を **6 → 0** に削減した。
- **MIR 共通インライン ＆ 選択的 1-CFA（`src/lir/132c8_mir_inline.scm`, `src/frontends/scheme/080b_cfa_monomorph.scm`）**: Scheme / C99 双方で再利用可能な単一ブロック純粋リーフ関数インライナ（ネストされた `%direct-call`/`%call`/`%indirect-call`/`%load`/`%store` を Fail-Closed で除外）および予算制御付き選択的 1-CFA（許可リスト高階ループ `map`/`fold`/`for-each` 限定、`k=1`・クローン予算付き）を追加した。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-12 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../../../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ Axiom 統合設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 前提・連携 Issue:
  - [Issue #1297 (Phase O1: 6 大モノリス Pass の Nanopass / Picopass 分割)](./1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)
  - [Issue #1294 (IR 検証 Phase V2: MIR/LIR 事後チェッカー＆Axiom 自動検証ブリッジ)](./1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)
  - [Issue #1295 (IR 検証 Phase V3: HIR 盲点の解消＆C99 sema 型付き AST / Self-SAST 監査)](./1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)
  - [Issue #1296 (IR 検証 Phase V4: PCO ＆ IR Mutation DAST)](./1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)
  - [Issue #1311 (PCO 自動シール・コントラクト発行 E2E パイプライン)](./1311-pco-auto-seal-contract-emission-e2e-pipeline.md)
  - [Issue #1312 (IR Mutation DAST MIR SSA 3-way オラクル＆CI 統合)](./1312-ir-mutation-dast-mir-ssa-triple-oracle-and-ci-integration.md)
  - [Issue #1320 (コンパイラ衛生・PEG ReDoS Self-SAST ルールパック)](./1320-compiler-hygiene-and-peg-redos-sast-rule-pack.md)
- 後続 Issue:
  - [Issue #1299 (Phase O3: 静的一意性解析・GC 互換限定 FBIP・スコープリージョン推論)](../../1299-opt-o3-static-uniqueness-fbip-and-region-inference.md)
  - [Issue #1300 (Phase O4: MIR 汎用ループ展開＆SLP 自動ベクトル化)](../../1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)
  - [Issue #1301 (Phase O5: Graph Coloring・DAG 命令スケジューリング＆宣言的 Peephole)](../../1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)

---

## 3. 変更ファイル一覧 / Changed Files

### 新規モジュール・テスト
- [src/lir/132c0_mir_egraph.scm](../../../../src/lir/132c0_mir_egraph.scm) — 有界基本ブロック e-graph エンジン（Union-Find＋Hash-Consing・コスト最小抽出・4 `define-picopass` 規則）
- [src/lir/132b2_c99_sra.scm](../../../../src/lir/132b2_c99_sra.scm) — C99 ローカル構造体 SRA（直線ベース畳み込み＋ホットリーフループ scratch / callee-saved 昇格＋Fail-Closed ガード）
- [src/lir/132c8_mir_inline.scm](../../../../src/lir/132c8_mir_inline.scm) — Scheme / C99 共通 MIR SSA 単一ブロック純粋リーフインライナ
- [tests/lir/test_opt_o2_egraph_sra_1cfa.scm](../../../../tests/lir/test_opt_o2_egraph_sra_1cfa.scm) — Phase O2 5 グループ単体・予算負例テスト（35 アサーション）
- [tests/c99/test_c99_sra_e2e.sh](../../../../tests/c99/test_c99_sra_e2e.sh) — `bin/proteus-cc -O2` vs GCC E2E パリティ＋ホットループ `[rsp - ...]` 削減計測

### 更新ファイル
- [src/frontends/scheme/080b_cfa_monomorph.scm](../../../../src/frontends/scheme/080b_cfa_monomorph.scm) — 予算制御付き選択的 1-CFA（`cfa-1cfa-analyze-program`, `get-cfa-1cfa-site-targets`, `cfa-1cfa-stats`, `reset-cfa-1cfa-state!`, `cfa-build-1cfa-letrec-clones`）
- [src/core/pass_manager.scm](../../../../src/core/pass_manager.scm) — `pass-132a0-mir-egraph`, `pass-132a6-mir-inline`, `pass-132b2-c99-sra` 登録および `run-c99-o2-fixpoint-pipeline` の `post2` 後配置
- [src/core/module_header.scm](../../../../src/core/module_header.scm) — 新規 18 シンボルエクスポート追加
- [src/driver/entries/compiler_entry.scm](../../../../src/driver/entries/compiler_entry.scm) — O2 パス状態初期化接続
- [mk/sources.mk](../../../../mk/sources.mk) — `LIR_SSA_PASSES` に 3 モジュール追加（`WASM_CC_SRCS` は無変更 `+0 B`）
- [mk/test_compiler.mk](../../../../mk/test_compiler.mk) — `test_opt_o2` ターゲット追加
- [tests/lir/test_ir_mutation_dast.scm](../../../../tests/lir/test_ir_mutation_dast.scm) — `mir-ssa-egraph-optimize` / `mir-ssa-inline-optimize` を `mir-dast-run-132c-pipeline` に接続

---

## 4. セキュリティ・安全性・リソース制約分析 / Security & Threat Analysis (CWE)

| CWE / リスク | 脅威ベクトル | 実装済み対策（Fail-Closed） |
|---|---|---|
| **CWE-400**（リソース消費・飽和爆発） | 等式飽和の e-node 指数爆発・1-CFA クローン爆発 | BB あたり `max-enodes=512`, `max-eclasses=256`, `max-iters=6`, `max-fuel=4096`。打ち切り時は安全に直前解を返す Fail-Closed。1-CFA は `k=1`・許可リスト高階ループ限定＋クローン予算付き |
| **CWE-758**（意味論逸脱 / `%poison`・`%ub` 破壊） | トラップ除算・剰余の投機的再配置 | e-graph は純粋・全定義整数／ビット演算のみ対象（`%idiv` 等は無変更保持）。MIR SSA Mutation DAST 3-way オラクル＋5-way 差動＋EMI で等価性を確認 |
| **CWE-119 / CWE-787**（エイリアス誤判定・部分重なり SRA 破壊） | `&s` / `&s.f`、`union` / 型パンニング、ビットフィールド、`setjmp`、`%memory-fence`、`%inline-asm`、`%raw-asm`、`%c-alloca`、`%c-atomic-*` の誤スカラー化 | すべて Fail-Closed でスキップ。`setjmp_struct`（C99 §7.13.2.1p3 の非 `volatile` 自動変数不定ケース）も `-O0`/`-O2` ともにスタック保持で `71`（`gcc -O0` と一致）を維持 |

---

## 5. 検証結果 / Verification Results (2026-12-29)
- **静的ゲート**:
  - `make lint_sexpr`: **743 files PASS**
  - `make verify_module_headers`: **0 errors**
  - `make verify_wasm_stubs_parity`: **26/35/7 + 11 PASS**
  - `PROTEUS_BASELINE_REF=f5bb7b8 make check_scheme_no_diff`: **0 diff lines** across 2 Scheme suites
- **Phase O2 ＆ 回帰スイート**:
  - `make test_opt_o2`: **35 / 35 PASS**
  - `tests/c99/test_c99_sra_e2e.sh`: GCC `-O2` パリティ（`r1..r6`: `1870,770,1410,21474836510,437,78`）＋ Fail-Closed `setjmp_struct` パリティ（vs GCC `-O0`: `71`）、**`loop_struct` ホットループ `[rsp - ...]` 命令削減: 6 → 0**
  - `make test_pass_manager`: **214 / 214 PASS**
  - `make test_pass_manager_cache_invalidation`: **85 / 85 PASS**
  - `make test_0cfa_devirt_monomorph`: **35 / 35 PASS**
  - `make test_ir_mutation_dast_smoke`: **179 / 179 PASS**（triple oracle `<lir-vm> == x86-64 == C99` 一致）
  - `make test_self_sast`: **169 / 169 PASS**
  - `make proof_check`: PASS（0-byte theorem erasure 確認）
  - `make test_c99_pco_e2e`: **9 / 9 PASS**
- **差動・大規模 TU 予算・Lua E2E**:
  - `make test_backend_4way_diff`: **24 / 24 PASS** ＋ negative divergence self-test **5 / 5 PASS**
  - `make test_emi_csmith_diff`: **60 / 60 PASS**
  - `make test_c99_large_tu_budget`: PASS（10,322 lines: `rss=304MB`, `time=3334ms`）
  - `make test_cpython_tu_budget`: **6 / 6 PASS**（`parser.c` 502MB / `unicodeobject.c` 481MB / `posixmodule.c` 360MB / `pylifecycle.c` 317MB / `pystate.c` 399MB / `ceval.c` 264MB）
  - `make test_lua_e2e`: ALL PASS（26 modules `final OK !!!`, `all.lua` 0.93x vs GCC `-O2`, `big.lua` 0.94x）
- **3 段階セルフホスティングブートストラップ ＆ バイナリ**:
  - `BOOTSTRAP_JOBS=2 ./bootstrap.sh`: **stage2-modular == stage3-modular ビット完全一致**（SHA-256: `686eaf31277639e1ed6deecf5cba59b4229a39e2c93e764cbe09e33fe5627ab6`, `bin/proteus-boot`: `12,979,888 B`, Stage 3 smoke test `output: 42`）
  - `make -j4 jit cng vm`: PASS（`bin/proteus`, `bin/proteus-cng`, `bin/proteus-vm`）
  - Stage 0a Self-SAST 注記: `src/lir/132c0_mir_egraph.scm` に非ブロッキング警告/指摘 5 件（`SAST-SELFHOST-005` `set!` 4 件、`SAST-SELFHOST-008-FUEL` `iter-loop` 1 件）あり — 後続衛生改善で box 化＋明示 fuel 化可能。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] 有界 e-graph が CWE-400 予算負例テスト（ノード／反復／燃料打ち切り）、`make test_ir_mutation_dast_smoke`、`make test_backend_4way_diff`、`make test_emi_csmith_diff` を 100% PASS すること
- [x] C99 ローカル構造体 SRA が正例／負例テストを 100% PASS し、対象マイクロベンチマークのスタック load/store 削減（`loop_struct`: `6 -> 0`）が実測されること
- [x] 選択的 1-CFA が `make test_c99_large_tu_budget` および `make test_cpython_tu_budget` のコンパイル時間・RSS 予算内で高階関数脱仮想化を改善すること
- [x] `make verify_module_headers`、`make verify_wasm_stubs_parity`、`make lint_sexpr`、`make test_self_sast` が PASS すること
- [x] `make check_scheme_no_diff`（0 diff）および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
