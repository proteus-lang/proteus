---
ID: 1357
種別: Feature
優先度: High
ステータス: Closed
完了日: 2027-01-02
---

# [FEAT/ENH] Axiom equiv normalize.scm の真の O(1) 整数 ID Hash-Consing E-DAG 化 ＆ mod 2^64 分配則・多倍長キャリー伝播正規化 (ID: 1357)

## 1. 概要 / Summary
記号式正規化器（[normalize.scm](../../../../src/axiom/equiv/normalize.scm)）の `%equiv-intern`（旧 `open-output-string` + `write` + 線形 `assoc`）を、**512 バケット整数ノード ID Hash-Consing DAG** へ刷新し、構造比較（`%equiv-expr-cmp` / `%equiv-expr<?`）・整数 ID 比較（`equiv-dag-eq?`）・有界 mod $2^{64}$ 多項式標準形・多倍長キャリー／オーバーフロー正規化（`sym-carry` / `sym-uaddo` / `sym-uaddo3`）を実装した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1039 (Multi-Matching Points & Guarded Fallback Simulation)](./1039-implement-multi-matching-points-and-guarded-fallback-simulation.md)
  - [normalize.scm](../../../../src/axiom/equiv/normalize.scm)
  - [symexec.scm](../../../../src/axiom/equiv/symexec.scm)
- 連携 Issue:
  - [Issue #1359 (Pass 128/132c/133 向けハイブリッド翻訳検証モード --tv-pass)](../../1359-axiom-equiv-per-pass-hybrid-translation-validation-mode.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [normalize.scm](../../../../src/axiom/equiv/normalize.scm)（O(1) 512 バケット整数 ID DAG、ゼロ `open-output-string`、mod $2^{64}$ 多項式標準形、`sym-uaddo` / `sym-carry` / `sym-uaddo3`）
- [x] [symexec.scm](../../../../src/axiom/equiv/symexec.scm)（`%adc`/`%uaddo` 記号実行、`proof-sym-exec-block` 共有 DAG 伝播）
- [x] [module_header.scm](../../../../src/core/module_header.scm)（新規 DAG 公開シンボル 10 件エクスポート）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（`test_axiom_hash_consing_dag` 登録 ＆ `LINT_SEXPR` 追加）
- [x] [test_axiom_hash_consing_dag.scm](../../../../tests/axiom/test_axiom_hash_consing_dag.scm)（新規：Groups 1–5、600 ノード共有 DAG 含む）
- コア TCB 4 ファイルは無変更（`verify_tcb_ratchet`: `total=1473/1600 lines, 0 forbidden symbols`）。

---

## 4. 実装内容 / Implementation Summary
Branch: `feat/1357-axiom-equiv-o1-hash-consing-dag-and-carry-norm`

1. **[normalize.scm](../../../../src/axiom/equiv/normalize.scm) — O(1) 整数 ID Hash-Consing DAG**: `%equiv-sexpr->key`（`open-output-string` + `write`）と線形 `assoc` を完全撤廃し、512 バケット純粋 modulo 構造ハッシュ（`%equiv-hash-expr` mod `536870911`）・型ランク構造比較（`%equiv-expr-cmp` / `%equiv-expr<?`）・`equiv-make-dag` / `equiv-dag-intern!` / `equiv-dag-lookup-id` / `equiv-dag-id->expr` / `equiv-dag-node-count` / `equiv-dag-eq?` / `equiv-norm-expr-in-dag` を実装。`*proof-equiv-max-nodes* = 2048` 上限を $O(1)$ で Fail-Closed 強制（CWE-400）。
2. **[normalize.scm](../../../../src/axiom/equiv/normalize.scm) — mod $2^{64}$ 多項式標準形 ＆ キャリー正規化**: `*proof-equiv-max-poly-terms* = 64` 有界平坦化（`sym-add` / `sym-sub` / `sym-neg` / `sym-mul`）、係数合算 mod $2^{64}$、`0` 係数消去、スカラー定数分配（`sym-add` / `sym-sub`）、シフト `0 <= k < 64` → `2^k mod 2^64` 統一、および `sym-uaddo` / `sym-carry` / `sym-uaddo3`（定数オーバーフロー畳み込み・0 単位元消去・可換ソート）を実装。
3. **[symexec.scm](../../../../src/axiom/equiv/symexec.scm) ＆ [module_header.scm](../../../../src/core/module_header.scm)**: `%adc` / `%uaddo` 記号実行ステップと `proof-sym-exec-block` 内での共有 `*proof-equiv-active-dag*` 伝播を追加し、公開シンボルをエクスポート。

---

## 5. 検証結果 / Verification Results (DoD)
- [x] `normalize.scm` コード行に `open-output-string` 0 件
- [x] `make test_axiom_hash_consing_dag`: **PASS**（Groups 1–5、600 ノード共有 DAG 含む）
- [x] `make test_proof_equiv_v2`: **20/20 PASS**
- [x] `make test_axiom_simulation`: **52/52 PASS**
- [x] `make test_axiom_equiv_of_meets`: **19/19 PASS**
- [x] `make test_axiom_kernel`: **53/53 PASS**
- [x] `make test_axiom_bv_solver`: **70/70 PASS**
- [x] `make verify_tcb_ratchet`: **PASS**（`total=1473/1600 lines, 0 forbidden symbols`）
- [x] `make verify_kernel_boundary verify_zero_gauche`: **PASS**（0 upward refs, zero Gauche）
- [x] `make lint_sexpr verify_module_headers`: **PASS**（809 ファイル均衡、0 errors）
- [x] `./bootstrap.sh && make -j4 jit cng vm && make sync_public_claims`: **PASS**（Stage 0a 0 violations, Stage 0b PASS, Stage 0c **83/83 PASS**, 全 18 モジュール + `stage2-modular == stage3-modular` SHA-256 `ceb6a74aa76ac2a62177dbda89699694457eb588e8c80b1dae52997a6de35103`, `15,901,696 B`）
- [x] `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: 0 diff lines across 2 Scheme suites, baseline=`5a94653`, engine=`gosh`）
- [x] `make test_verify_regression`: **73/73 PASS**
- [x] `bash .githooks/pre-commit`: コミット前に確認
