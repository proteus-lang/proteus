---
ID: 1346
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] Axiom PCO 封印の Phase O4（SLP ベクトル化）・O5（宣言的 Peephole 網羅 LRAT 検証）・自動 Superopt ループへの全面接続 (ID: 1346)

## 1. 概要 / Summary
[Issue #1311](./closed/1000-1499/1311-pco-auto-seal-contract-emission-e2e-pipeline.md) により、Axiom の偽造不能シール（`*proof-seal-cap*` / `%proof-seal`）を用いた Scheme BCE・C99 `restrict`・Fuel 免除の E2E 接続が完了した。

次の段階として、現在開発中の高度な最適化群と Verified Superoptimization を Axiom の数学的保証へ全面直結する。
1. **Phase O4（[Issue #1300](./closed/1000-1499/1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)）との PCO 接続**: `define-lir-contract` の非重複証明（`non-overlapping?`）および `:bounds-checked` シールを MIR ループ展開・SLP 自動ベクトル化パスが消費し、冗長な実行時エイリアスガードおよびスカラー末尾チェックを安全に省略する。
2. **Phase O5（[Issue #1301](./closed/1000-1499/1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)）との網羅等価検証接続**: `define-picopass` + `fuse-window-rules` で宣言的化された全 x86-64 / AArch64 ピープホール規則を、CI ビルドゲートで [peephole_exhaustive_verifier.scm](../../src/core/verify/peephole_exhaustive_verifier.scm) ＋ [bv_solver.scm](../../src/axiom/equiv/bv_solver.scm)（LRAT 検証）により自動全件証明する。
3. **プロファイラ駆動 Verified Superopt ループの実運用統合**: [patch_apply.scm](../../src/axiom/equiv/patch_apply.scm)（`--superopt-verify`）をベンチマークプロファイラと接続し、ホット関数パッチを「Prefilter → TCB 4 段監査＋LRAT 等価証明 → 実測ベンチゲート → 自動適用」まで一気通貫で回せる運用ワークフローを確立する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1311 (PCO 自動発行↔消費 E2E パイプライン)](./closed/1000-1499/1311-pco-auto-seal-contract-emission-e2e-pipeline.md)
  - [peephole_exhaustive_verifier.scm](../../src/core/verify/peephole_exhaustive_verifier.scm)
  - [patch_apply.scm](../../src/axiom/equiv/patch_apply.scm)
- 前提・連携 Issue:
  - [Issue #1300 (最適化基盤 Phase O4: MIR ループ展開・SLP 自動ベクトル化)](./closed/1000-1499/1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)
  - [Issue #1301 (最適化基盤 Phase O5: グラフ彩色・DAG スケジュール・宣言的ピープホール)](./closed/1000-1499/1301-opt-o5-graph-coloring-dag-scheduling-and-declarative-peephole.md)
  - [Issue #1343 (bv_solver / symexec の演算カバレッジ拡張 ＆ LRAT キャッシュ)](./closed/1000-1499/1343-axiom-bv-solver-div-rem-simd-fp-and-incremental-lrat.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [proof_verifier.scm](../../src/axiom/proof_verifier.scm)
- [ ] [peephole_exhaustive_verifier.scm](../../src/core/verify/peephole_exhaustive_verifier.scm)
- [ ] [patch_apply.scm](../../src/axiom/equiv/patch_apply.scm)
- [ ] [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)
- [ ] [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm)
- [ ] [ci.yml](../../.github/workflows/ci.yml)
- [ ] `tests/axiom/test_pco_o4_o5_superopt_e2e.sh`（新規）

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1346-axiom-pco-o4-o5-superopt-integration`

> （`polish-issue` フェーズで詳細化予定）

1. O4 の SLP ベクトル化・ループ展開パスへ PCO `non-overlapping?` / `:bounds-checked` 消費フックを接続し、`*proof-stats*` に `pco-vec`（新カウンタまたは `pco-alias` 拡張）を可視化する。
2. O5 の宣言的ピープホール規則レジストリを走査し、未証明ルールが 1 件でも増えると FAIL する CI ゲート `make verify_all_peephole_rules_axiom` を構築する。
3. 実ベンチマーク（Lua コアまたは Scheme ホットループ）に対して `--superopt-verify` バッチ実行を行い、証明通過パッチのみが適用され、偽造・誤パッチが全段で拒否されることを実証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] O4 SLP ベクトル化が Axiom 非重複封印を消費して冗長エイリアスガードを安全に除去し、非証明コードでは保守的ガードを維持すること
- [ ] `make verify_all_peephole_rules_axiom` で O5 の宣言的ピープホール全規則が LRAT 検証付きで等価証明 PASS すること（意図的バグ規則注入で確実に反例検出）
- [ ] `--superopt-verify` の E2E パイプラインがホット関数ベンチマークで正当パッチ受理・不正パッチ拒否を実証すること
- [ ] `make verify_kernel_boundary`、`make check_scheme_no_diff`、`./bootstrap.sh` がすべて PASS すること
