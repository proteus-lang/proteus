---
ID: 1311
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] PCO（%proof-seal / define-lir-contract）の自動発行↔消費 E2E パイプライン接続 (ID: 1311)

## 1. 概要 / Summary
[Issue #1296](./closed/1000-1499/1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md) により [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm) および [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm) 側の `*proof-seal-cap*` 検証済み PCO 消費フックと `[proof-stats]` カウンタ（`pco-bce`/`pco-alias`/`pco-fuel`/`pco-meets`）が整備されたが、通常の C99 / Scheme コンパイル経路から自動発行される契約・封印がまだ限定的であり、`make proof_check` の実測値は `pco-bce=0 pco-alias=0 pco-fuel=0 pco-meets=0` に留まっている。

C99 および Scheme フロントエンドからの証明封印・契約の自動発行と MIR/LIR 降格時の引き継ぎを接続し、実ベンチマークおよび `proof_check` 上で PCO 最適化を実効化する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1296 (IR 検証 Phase V4: PCO ＆ IR 直接ミューテーション DAST)](./closed/1000-1499/1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [c99_lower_mir.scm](../../src/frontends/c99/c99_lower_mir.scm)
- [ ] [sema.scm](../../src/frontends/c99/sema.scm)
- [ ] [120_alias_escape.scm](../../src/frontends/scheme/120_alias_escape.scm)
- [ ] [typed_lir.scm](../../src/axiom/typed_lir.scm)
- [ ] [proof_verifier.scm](../../src/axiom/proof_verifier.scm)
- [ ] [132c_mir_ssa_opts.scm](../../src/lir/132c_mir_ssa_opts.scm)
- [ ] [133d_lir_c99_opt.scm](../../src/lir/133d_lir_c99_opt.scm)
- [ ] [test_proof_compiler_contracts.scm](../../tests/axiom/test_proof_compiler_contracts.scm)
- [ ] [test_axiom_typed_lir.scm](../../tests/axiom/test_axiom_typed_lir.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1311-pco-auto-seal-emission-e2e`

> （`polish-issue` フェーズで詳細化予定）

1. **C99 側**: `restrict` ポインタ引数・固定長ローカル配列の非重複・境界情報を [sema.scm](../../src/frontends/c99/sema.scm) / [c99_lower_mir.scm](../../src/frontends/c99/c99_lower_mir.scm) で `define-lir-contract` へ自動合成し、ホットループの LICM 巻き上げ（`pco-alias`）・EBB 転送・境界チェック除去（`pco-bce`）を駆動する。
2. **Scheme 側**: `define/total`（`:terminating`）や `vector-ref/checked`（`:bounds-checked`）等の検証済み封印を MIR/LIR 降格まで保持し、既存の `*proof-seal-cap*` Fail-Closed 規約（`PROOF-CWE-807`）を維持したまま消費側へ渡す。
3. `make proof_check` および C99/Scheme 回帰テストで実際の `[proof-stats]` カウンタ増加と性能改善（非退行）を検証する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] C99（`restrict`・固定長ローカル配列等）および Scheme（`define/total`・checked indexing）から `%proof-seal` / `define-lir-contract` が自動発行され、`132c`/`133d` で消費されること
- [ ] `make proof_check` の `[proof-stats]` で 1 つ以上の PCO カウンタ（`pco-bce`/`pco-alias`/`pco-fuel`/`pco-meets`）が非ゼロで計上され回帰監視されること
- [ ] 偽造属性・未封印属性に対する `PROOF-CWE-807` / `AXIOM-MEETS-003` Fail-Closed 検証および `verify_kernel_boundary` / `check_scheme_no_diff` / `BOOTSTRAP_JOBS=2 ./bootstrap.sh` が PASS すること
