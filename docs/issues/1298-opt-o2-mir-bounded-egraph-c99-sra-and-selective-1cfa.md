---
ID: 1298
種別: Feature
優先度: High
ステータス: Open (In Progress)
---

# [FEAT/ENH] 最適化基盤 Phase O2: MIR 有界基本ブロック e-graph（等式飽和）・C99 ローカル構造体 SRA・MIR 共通インライン＆選択的 1-CFA (ID: 1298)

## 1. 概要 / Summary
Phase O1（[Issue #1297](./closed/1000-1499/1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)）で整備した単一責務 Nanopass 基盤の上に、**Phase Ordering 問題の根本解決とデータ表現最適化** を担う 3 つの高 ROI アルゴリズムを導入する（**最適化基盤 Phase O2**）。

- **有界基本ブロック e-graph（`src/lir/132c0_mir_egraph.scm`）**: [normalize.scm](../../src/axiom/equiv/normalize.scm)（`419` 行）の Hash-Consing DAG 設計を応用し、`L_mir_ssa` 基本ブロック内の純粋算術・ビット演算 DAG に等式飽和とコスト最小抽出を適用する。ノード数・e-class 数・反復回数に厳格な上限（CWE-400 防御）を設け、手書き畳み込み規則の順序依存・肥大化を解消する。
- **C99 ローカル構造体 SRA（MIR 層）**: [132b_c99_mem2reg.scm](../../src/lir/132b_c99_mem2reg.scm)（`1,032` 行）を拡張し、アドレス非エスケープの C99 ローカル `struct` 各フィールドを独立した SSA 仮想レジスタへ分解する（Lua / CPython の短命構造体スタックスロット負荷を削減）。
- **MIR 共通インライン ＆ 選択的 1-CFA**: Scheme / C99 双方で再利用可能な MIR 小関数インライン経路を整備するとともに、`080b_cfa_monomorph.scm`（O1 分割後）にて全プログラム状態爆発を避ける **予算制御付き選択的 1-CFA**（高階イテレータ `map` / `fold` / `for-each` / 局所クロージャループ限定）を追加する。

### 現状ベースライン（2026-12-29 実測 / post-`#1311`）
- [normalize.scm](../../src/axiom/equiv/normalize.scm)（`419` 行）: `equiv-norm-expr`, `%equiv-norm-core-d`, `fuel-box` 付き Hash-Consing DAG 正規化がすでに稼働。
- [132b_c99_mem2reg.scm](../../src/lir/132b_c99_mem2reg.scm)（`1,032` 行）: `%c99-m2r-promote-leaf-slots`, `%c99-m2r-compute-escape-floor`, `%c99-m2r-forward-blocks`, `%c99-m2r-elim-dead-stores-intra-block`, `c99-lir-mem2reg-optimize` — 現状はスカラー局所スロット昇格のみで、非エスケープ局所 `struct` フィールドはスタック上に残留する。
- [080_annotator.scm](../../src/frontends/scheme/080_annotator.scm)（`1,887` 行）: `cfa-monomorphize-all`（L1765）, `cfa-try-specialize-letrec-loop`（L1579）, `cfa-mono-expr`（L1652）— 現状は 0-CFA / トップレベル HOF 単相化が中心。
- [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm)（`2,794` 行）: `lir-inline-static-c99-functions`（L757）— 現状は C99 専用静的インライナであり、Scheme / C99 共通 MIR 小関数インライン経路が未整備。
- [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)（`2,533` 行）＋ `#1311` PCO 非エイリアス情報（`pco-fn-disjoint-base-pairs`）がすでに利用可能。

---

## 2. トレーサビリティ / Traceability
- 関連設計書:
  - [DSN-33-12 階層型パス融合（Pipeline / Pass / Nanopass / Picopass）＆ DAG 最適化基盤設計書](../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)
  - [DSN-33-13 Typed Machine LIR ＆ マルチターゲットバックエンド設計書](../designs/DSN-33-13-proteus_typed_machine_lir_and_multi_target_backend_architecture.md)
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ Axiom 統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 前提・連携 Issue:
  - [Issue #1297 (Phase O1: 6 大モノリス Pass の Nanopass / Picopass 分割)](./closed/1000-1499/1297-opt-o1-decompose-monolith-passes-into-nanopass-picopass-femtopass.md)
  - [Issue #1294 (IR 検証 Phase V2: MIR/LIR 事後チェッカー＆Axiom 自動検証ブリッジ)](./closed/1000-1499/1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)
  - [Issue #1295 (IR 検証 Phase V3: HIR 盲点の解消＆C99 sema 型付き AST / Self-SAST 監査)](./closed/1000-1499/1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)
  - [Issue #1296 (IR 検証 Phase V4: PCO ＆ IR Mutation DAST)](./closed/1000-1499/1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)
  - [Issue #1311 (PCO 自動シール・コントラクト発行 E2E パイプライン)](./closed/1000-1499/1311-pco-auto-seal-contract-emission-e2e-pipeline.md)
  - [Issue #1312 (IR Mutation DAST MIR SSA 3-way オラクル＆CI 統合)](./closed/1000-1499/1312-ir-mutation-dast-mir-ssa-triple-oracle-and-ci-integration.md)
  - [Issue #1320 (コンパイラ衛生・PEG ReDoS Self-SAST ルールパック)](./closed/1000-1499/1320-compiler-hygiene-and-peg-redos-sast-rule-pack.md)
- 後続 Issue:
  - [Issue #1299 (Phase O3: 静的一意性解析・GC 互換限定 FBIP・スコープリージョン推論)](./1299-opt-o3-static-uniqueness-fbip-and-region-inference.md)
  - [Issue #1300 (Phase O4: MIR 汎用ループ展開＆SLP 自動ベクトル化)](./1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)
  - [Issue #1301 (Phase O5: Graph Coloring・DAG 命令スケジューリング＆宣言的 Peephole)](./1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files

### 既存ファイル（更新対象）
- [ ] [132b_c99_mem2reg.scm](../../src/lir/132b_c99_mem2reg.scm)
- [ ] [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)
- [ ] [normalize.scm](../../src/axiom/equiv/normalize.scm)
- [ ] [080_annotator.scm](../../src/frontends/scheme/080_annotator.scm)（O1 分割後は `080b_cfa_monomorph.scm`）
- [ ] [pass_manager.scm](../../src/core/pass_manager.scm)
- [ ] [module_header.scm](../../src/core/module_header.scm)
- [ ] [sources.mk](../../mk/sources.mk)
- [ ] [tests/lir/](../../tests/lir/)
- [ ] [tests/c99/](../../tests/c99/)

### 新規予定モジュール（未作成）
- `src/lir/132c0_mir_egraph.scm`（有界基本ブロック e-graph エンジン）
- `src/lir/132b2_c99_sra.scm`（C99 ローカル構造体 SRA；または `132b_c99_mem2reg.scm` 内 `femto`/`pico` 拡張）
- `src/lir/132c8_mir_inline.scm`（Scheme / C99 共通 MIR 小関数インライナ）

---

## 4. セキュリティ・安全性・リソース制約分析 / Security & Threat Analysis (CWE)

| CWE / リスク | 脅威ベクトル | 必須対策（Fail-Closed） |
|---|---|---|
| **CWE-400**（リソース消費・飽和爆発） | 結合則・分配則等の等式飽和による e-node 指数爆発、または 1-CFA クローン爆発によるコンパイル時間・RSS 暴走 | BB あたり `max-enodes`（例: `512`）、`max-eclasses`、反復上限 `max-iters`（例: `6`）を厳格設定。全飽和／Union-Find ループに `#1320` `SAST-SELFHOST-008-FUEL` 準拠の明示燃料カウンタを必須化。1-CFA は呼出文脈深さ `k=1` かつ許可リスト高階ループ限定＋`clone-budget-box` 上限付き |
| **CWE-758**（意味論逸脱 / `%poison`・`%ub` 破壊） | トラップを伴う除算・剰余の投機的再配置、符号付きオーバーフロー／`nsw` 境界の消失による誤最適化 | e-graph 書き換え規則は純粋・全定義演算のみ（または `%poison` / `%ub` 保存証明付き）に限定。全規則を [peephole_exhaustive_verifier.scm](../../src/core/verify/peephole_exhaustive_verifier.scm) と `#1312` MIR SSA Mutation DAST 3-way オラクルで検証 |
| **CWE-119 / CWE-787**（エイリアス誤判定・部分重なり SRA 破壊） | `&s` / `&s.f` でアドレス取得された構造体、`union` / 型パンニング、`volatile`、ビットフィールド、柔軟配列メンバ、非定数サイズ `memcpy`/`memset` の誤スカラー化 | `%c99-m2r-compute-escape-floor` を拡張した `femto` 非エスケープ解析で上記パターンをすべて Fail-Closed でスキップし、非重複固定レイアウトの局所スカラーフィールドのみ SRA 適用 |

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1298-opt-o2-egraph-c99-sra-1cfa`

1. **Phase 1 — 有界基本ブロック e-graph エンジン（`src/lir/132c0_mir_egraph.scm`）**:
   - [normalize.scm](../../src/axiom/equiv/normalize.scm) の Hash-Consing DAG 表現を参考に、Union-Find＋Hash-Consing e-node テーブルを実装する。
   - 純粋算術・ビット演算・定数結合の等式規則（`define-picopass` 互換）を宣言的に記述し、命令数・レジスタ圧力を考慮したコスト最小抽出器を実装する。
   - 予算超過時は安全に未展開または直前最良解を返す Fail-Closed 挙動とし、統計出力（適用数・燃料残量・打ち切り数）を `--proof-stats` / pass metrics と接続する。
2. **Phase 2 — C99 ローカル構造体 SRA（`132b_c99_mem2reg.scm` / `132b2_c99_sra.scm`）**:
   - `femto` 非エスケープ／非重複フィールド解析と `pico` スロット→SSA 仮想レジスタ置換を実装する。
   - `union` / `&s` / `&s.f` / `volatile` / ビットフィールド / 柔軟配列メンバ / 非定数 `memcpy` は Fail-Closed スキップし、`#1294` の `verify-ssa-dominance-and-phis` を事後実行する。
3. **Phase 3 — MIR 共通小関数インライナ ＆ 予算付き選択的 1-CFA**:
   - `133d` の C99 静的インライナのうちターゲット非依存の純粋リーフ関数インラインロジックを `src/lir/132c8_mir_inline.scm` として切り出し、Scheme / C99 双方から再利用可能にする（`check_scheme_no_diff` 維持のため opt-level / 機能ゲートを明確化）。
   - `080b_cfa_monomorph.scm` に `map` / `fold` / `for-each` / 局所 named-let 高階ループ限定の予算制御付き選択的 1-CFA（`k=1`・関数/TU クローン予算付き）を追加する。
4. **Phase 4 — 敵対的テスト・差動検証・マイクロベンチ**:
   - CWE-400 敵対的飽和入力テスト、C99 SRA 正例／負例（`&s`, `union`, `volatile`, `memcpy`）＋スタック load/store 削減マイクロベンチ、選択的 1-CFA 脱仮想化テストを追加する。
   - `make test_ir_mutation_dast_smoke`、`make test_backend_4way_diff`、`make test_emi_csmith_diff`、`make test_ir_verify_parallel` を実行する。

---

## 6. 完了条件 / Success Criteria (DoD)
- [ ] 有界 e-graph が CWE-400 予算負例テスト（ノード／反復／燃料打ち切り）、`make test_ir_mutation_dast_smoke`、`make test_backend_4way_diff`、`make test_emi_csmith_diff` を 100% PASS すること
- [ ] C99 ローカル構造体 SRA が正例／負例テストを 100% PASS し、対象マイクロベンチマークのスタック load/store 削減が実測されること
- [ ] 選択的 1-CFA が `make test_c99_large_tu_budget` および `make test_cpython_tu_budget` のコンパイル時間・RSS 予算内で高階関数脱仮想化を改善すること
- [ ] `make verify_module_headers`、`make verify_wasm_stubs_parity`、`make lint_sexpr`、`make test_self_sast`、`make test_ir_verify_parallel` が PASS すること
- [ ] `make check_scheme_no_diff`（0 diff またはゲート制御済みベースライン一致）および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
