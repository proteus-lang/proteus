---
ID: 1393
種別: Feature
優先度: Medium
ステータス: Closed
完了日: 2027-01-02
---

# [FEAT/ENH] Typed `L_mir_ssa` ↔ Axiom (`typed_lir.scm` / `bv_solver.scm`) 型契約自動合成 ＆ 幅認識ビットベクトル検証 (ID: 1393)

## 1. 概要 ＆ 現状コードベース調査結果 / Summary & Codebase Gap Analysis
Axiom 検証層（[typed_lir.scm](../../../../src/axiom/typed_lir.scm) の `define-lir-contract` および [symexec.scm](../../../../src/axiom/equiv/symexec.scm) / [normalize.scm](../../../../src/axiom/equiv/normalize.scm) / [bv_solver.scm](../../../../src/axiom/equiv/bv_solver.scm)）は、Untyped な `L_lir_core` / `L_lir_mach` に対して外付けで `:reg-types` や `:borrow` 契約を重ねて検証する設計となっている。

[Issue #1388](./1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md) / [Issue #1389](./1389-verify-mir-ssa-strict-type-checker-and-mutation-dast.md) で Typed `L_mir_ssa` と機械型 SSOT が導入された後も、コードベースには以下の具体的なギャップが残っていた:

1. **`src/axiom/typed_lir.scm`（623 行 → 拡張）**:
   - `*tl-valid-reg-types*` は `*canonical-lir-machine-types*`（[lir_semantics.scm](../../../../src/lir/lir_semantics.scm)）へ統一済みであり、`%tl-mty-bytes` も `lir-mty-byte-size` に委譲済み。
   - しかし `define-lir-contract` は依然 `:reg-types` の手動記述を前提としており、Typed `L_mir_ssa` の `(%reg mty sym)` オペランドや `(%block lbl ((%reg mty sym) ...) ...)` ブロック引数から `:reg-types` を自動合成する仕組みが存在しなかった。
   - `axiom-check-lir-meets` は `:reg-types` と実命令の `(%reg mty sym)` 注釈を突合していなかった。
   - `%tl-inst-mem-access` / `%tl-check-mem-accesses` / `%tl-check-concurrent-meets` / `%tl-find-backedge-span` / `%tl-rank-delta-in-span` / `%tl-safe-bounds-check-removable?` は裸のレジスタシンボルとフラットな `%label` 命令列を前提としており、`(%reg mty sym)` や `(%block ...)` を扱えなかった。
   - `axiom-contract->unary-facts` は `disjoint-range` / `disjoint-base` / `frame-preserved` のみを生成し、ビット幅・符号性ファクトを出力していなかった。
2. **`src/axiom/equiv/symexec.scm` ＆ `src/axiom/equiv/normalize.scm`**:
   - `%sym-reg-ref` / `%sym-reg-set` はオペランドの生の `assoc` / `equal?` をキーとするため、`(%reg i32 x)` と `x` の同一性を認識できず、レジスタの `mty` を追跡していなかった。
   - `proof-sym-step` はレガシーな 4 要素 `(trunc dst src width)` 形式のみを扱い、Typed `L_mir_ssa` の `(%trunc mty dst src)` / `(%zext mty dst src)` / `(%sext mty dst src)` や 5 要素の `%load-typed` / `%store-typed` に未対応だった。また CFG 実行器は `(%block lbl params body...)` を展開しなかった。
   - `normalize.scm` は `unary-facts` の幅情報を用いた `trunc` / `zext` / `sext` の定数畳み込み・冪等化・冗長 `trunc` 除去に未対応だった。
3. **`src/axiom/equiv/bv_solver.scm`**:
   - `%bv-make-ctx` および `%bv-solve-goal-at-width` はすでに任意ビット幅 `width` を受け取れるが、`axiom-bv-check-formula` の Stage 2 が常に **`64`-bit 固定** で、`axiom-bv-prove-implication` も `unary-facts` 引数を無視していた。
4. **`src/axiom/proof_verifier.scm`**:
   - PCO 契約照会が登録済み契約を Typed `L_mir_ssa` 由来の `:reg-types` 合成・矛盾検査なしにそのまま参照していた。
5. **TCB ラチェットベースライン（[verify_tcb_ratchet.scm](../../../../scripts/verify_tcb_ratchet.scm)）**:
   - 現行合計 **1,473 / 1,600 行**（`lrat_checker.scm`: 367/420、`obs_spec.scm`: 361/420、`kernel.scm`: 315/360、`security_check.scm`: 430/480、禁止シンボル 0）。**TCB 膨張 +0 行** を維持。

---

## 2. トレーサビリティ / Traceability
- 前提 Issue:
  - [Issue #1388 (機械型語彙 SSOT 統一 ＆ `L_mir_ssa` Strict Typed スキーマ化)](./1388-mir-machine-type-ssot-and-strict-typed-l-mir-ssa-schema.md)
  - [Issue #1389 (`verify-mir-ssa` 厳格型検査 ＆ ミューテーション DAST 連動)](./1389-verify-mir-ssa-strict-type-checker-and-mutation-dast.md)
  - [Issue #1392 (Typed `L_mir_ssa` からの Wasm32 ネイティブ型付きローカル ＆ クリーン Portable C 直接降格)](./1392-typed-mir-direct-wasm32-locals-and-clean-portable-c.md)
- 関連資料 ＆ 連携 Issue:
  - [DSN-33-46 Axiom 形式検証 ＆ 等価性証明アーキテクチャ設計書](../../../designs/DSN-33-46-proteus_axiom_formal_verification_and_equiv_architecture.md)
  - [Issue #1343 (Axiom `bv_solver`/`symexec` 演算カバレッジ拡張)](./1343-axiom-bv-solver-div-rem-simd-fp-and-incremental-lrat.md)
  - [Issue #1345 (Axiom `typed_lir` 依存長スライス ＆ 並行 `Meets` 拡張)](./1345-axiom-typed-lir-dynamic-slice-bounds-and-concurrent-atomic-meets.md)

---

## 3. 脅威モデル・TCB 最小性・セキュリティ不変条件 / Threat Model, TCB Minimalism & Security Invariants

1. **CWE-843（型混同 / 契約と IR の型矛盾）**:
   - 明示契約 `:reg-types` と Typed `L_mir_ssa` の `(%reg mty sym)` 注釈が食い違う場合、同一 SSA レジスタに複数の異なる `mty` が現れる場合、または `lir-canonical-machine-type?` が偽となる未知 `mty` が現れた場合は、必ず Fail-Closed で **`AXIOM-MEETS-005`**（`reg-type-contract-conflict` / `inconsistent-mir-reg-type` / `unknown-mir-reg-type`）を返して拒否。
2. **CWE-681（不健全な幅縮小 / 切り詰め偽装）**:
   - `%bv-infer-safe-width` は全自由レジスタの単一 GPR 整数型幅 `<= w ∈ {8,16,32}`、定数・シフト量・`trunc`/`zext`/`sext` 幅の適合、64-bit 専用演算不使用の 4 条件をすべて満たす場合のみ縮小。それ以外（未型・混在・矛盾・広幅）は厳密 **`64`-bit** へ Fail-Closed フォールバック。Stage 1（8-bit 高速反証）は必ず対象幅 `target-w` で反例評価し、`target-w > 8` で 8-bit UNSAT を信頼しない。
3. **CWE-345（証明検証不足）**:
   - 縮小幅（`8` / `16` / `32`-bit）の UNSAT 結果もすべて `%bv-run-verified-search` 経由で `lrat-verify-unsat-detailed` を通過。
4. **CWE-807（偽造シール / ケイパビリティバイパス）**:
   - 自動合成された契約でも、偽造 `%proof-seal` / `:meets-verified` 検査（`AXIOM-MEETS-003`）および正規 `*proof-seal-cap*` による封印手順を一切バイパスしない。
5. **TCB 最小性・ラチェット遵守**:
   - 4 つの TCB ラチェット対象は **+0 行**（`1,473 / 1,600` 行・禁止シンボル 0）を維持。
6. **セルフホスティング ＆ Scheme コード不変性**:
   - `make lint_sexpr`（838 ファイル）および `make check_scheme_no_diff`（`0 diff`）を維持。

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [typed_lir.scm](../../../../src/axiom/typed_lir.scm)（Typed `L_mir_ssa` `:reg-types` 自動合成・`%block` / `(%reg mty sym)` 透過走査・`AXIOM-MEETS-005` 矛盾拒否・`(reg-type ...)` / `(bv-width ...)` ファクト出力）
- [x] [symexec.scm](../../../../src/axiom/equiv/symexec.scm)（`(%reg mty sym)` 正規化・Typed MIR `%trunc`/`%zext`/`%sext`/`%load-typed`/`%store-typed`・`%block` 展開・狭幅ラップ）
- [x] [normalize.scm](../../../../src/axiom/equiv/normalize.scm)（`trunc` / `zext` / `sext` の幅認識畳み込み・冪等化・`%equiv-lookup-bv-width` による冗長 `trunc` 除去）
- [x] [bv_solver.scm](../../../../src/axiom/equiv/bv_solver.scm)（`%bv-infer-safe-width`・幅パラメータ化具体評価・`axiom-bv-check-formula-at-width` / `axiom-bv-check-formula-with-facts`・`*axiom-bv-last-stats*` / `axiom-bv-last-stats`）
- [x] [proof_verifier.scm](../../../../src/axiom/proof_verifier.scm)（`pco-fn-disjoint-base-pairs` への `axiom-merge-lir-contract-with-mir` 連動）
- [x] [module_header.scm](../../../../src/core/module_header.scm)（新規公開シンボル 6 件のエクスポート追加）
- [x] [test_axiom_typed_lir.scm](../../../../tests/axiom/test_axiom_typed_lir.scm)（Group 11: 自動合成・`AXIOM-MEETS-005` 拒否・`unary-facts`・PCO 連動テスト追加）
- [x] [test_axiom_bv_solver.scm](../../../../tests/axiom/test_axiom_bv_solver.scm)（Group 7: 8/16/32-bit LRAT 検証・SAT 変数削減・CWE-681 フォールバック・End-to-End シミュレーション追加）
- 参照・回帰確認（読み取り専用）:
  - [lir_semantics.scm](../../../../src/lir/lir_semantics.scm)
  - [verify_tcb_ratchet.scm](../../../../scripts/verify_tcb_ratchet.scm)
  - [test_axiom_kernel.scm](../../../../tests/axiom/test_axiom_kernel.scm)
  - [test_cert_export_and_tcb_ratchet.scm](../../../../tests/axiom/test_cert_export_and_tcb_ratchet.scm)

---

## 5. 実装方針 / Implementation Plan
Target Branch: `feat/1393-typed-mir-axiom-contract-auto-synthesis`

1. `src/axiom/typed_lir.scm`: `%tl-typed-reg?` / `%tl-unwrap-reg` / `%tl-reg-mty` / `%tl-flatten-mir-insts`、`axiom-synthesize-reg-types-from-mir`、`axiom-merge-lir-contract-with-mir`、`axiom-synthesize-lir-contract` を実装。`axiom-check-lir-meets`・`%tl-*` ヘルパを `%block` / `(%reg mty sym)` 対応化し、`axiom-contract->unary-facts` に `(reg-type ...)` / `(bv-width ...)` 出力を追加。
2. `src/axiom/equiv/symexec.scm` ＆ `src/axiom/equiv/normalize.scm`: `(%reg mty sym)` 正規化、4 要素 Typed MIR `%trunc`/`%zext`/`%sext`、5 要素 `%load-typed`/`%store-typed`、狭幅ラップ、`%block` 展開、`trunc`/`zext`/`sext` 定数畳み込み・冪等化・冗長 `trunc` 除去を実装。
3. `src/axiom/equiv/bv_solver.scm`: `%bv-extract-reg-widths`、`%bv-infer-safe-width`、`%bv-u-at` / `%bv-s-at` / `%bv-eval-at-width` / `%bv-eval-pred-at-width` / `%bv-model-refutes-at-width?`、`axiom-bv-check-formula-at-width`、`axiom-bv-check-formula-with-facts`、`axiom-bv-last-stats` を実装し、`axiom-bv-prove-implication` へ `unary-facts` を接続。
4. `src/axiom/proof_verifier.scm` ＆ `src/core/module_header.scm`: `pco-fn-disjoint-base-pairs` へ `axiom-merge-lir-contract-with-mir` を接続し、新規公開シンボル 6 件をエクスポート。
5. `tests/axiom/test_axiom_typed_lir.scm`（Group 11）および `tests/axiom/test_axiom_bv_solver.scm`（Group 7）へテストを追加。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] Typed `L_mir_ssa`（`%block` + `(%reg mty sym)`）から `:reg-types` 契約が自動合成され、明示契約との型矛盾・同一レジスタ複数 `mty`・未知 `mty` が **`AXIOM-MEETS-005`** で Fail-Closed 拒否されること（`test_axiom_typed_lir`: **140/140 passed**）
- [x] `axiom-contract->unary-facts` が `(reg-type ...)` および `(bv-width ...)` を出力し、`symexec.scm` / `normalize.scm` / `bv_solver.scm` へ自動供給されること
- [x] `bv_solver.scm` が 8/16/32-bit 型幅の証明を LRAT 検証付き（`lrat-verify-unsat-detailed`）で実行でき、`axiom-bv-last-stats` で `vars(32-bit) < vars(64-bit)` および `vars(8-bit) < vars(32-bit)` の削減が確認され、未型・混在・広幅・矛盾入力では CWE-681 に従い厳密 `64`-bit へ Fail-Closed フォールバックすること（`test_axiom_bv_solver`: **95/95 passed**）
- [x] `make verify_tcb_ratchet` および `make test_cert_export_and_tcb_ratchet` が **TCB 膨張 +0 行（`1,473 / 1,600` 行・禁止シンボル 0）** で PASS すること（`test_cert_export_and_tcb_ratchet`: **28/28 passed**）
- [x] Axiom 全回帰テストが 100% PASS すること（`test_axiom_typed_lir`: **140/140**, `test_axiom_bv_solver`: **95/95**, `test_axiom_kernel`: **53/53**, `test_axiom_equiv_of_meets`: **19/19**, `test_axiom_simulation`: **52/52**, `test_cert_export_and_tcb_ratchet`: **28/28**, `test_axiom_rewrite_lemmas`: **49/49**, `test_axiom_trace_refinement`: **33/33**, `test_axiom_audit`: **29/29**, `test_axiom_security_check`: **48/48**, `test_axiom_hash_consing_dag`: **PASS**）
- [x] 最終品質ゲート:
  - `make lint_sexpr`（838 ファイル）・`make verify_zero_gauche`・`make verify_module_headers`（0 エラー）・`make verify_wasm_stubs_parity`（32/57/7 stub＋13 slim pass）: **PASS**
  - 3 段階 `./bootstrap.sh`（Stage 0a: 変更ファイル違反 0 / Stage 0b: PASS / Stage 0c: **83/83** / 全 18 モジュール＋`proteus_kernel_stdlib`＋最終 ELF `stage2-modular == stage3-modular` SHA-256 `04311747a6019f94c2632fcaa2bb9065f494ee500e2740fc3b4e04d57ca80341`、`16,795,352 B`）＋ `make -j4 jit cng vm`: **PASS**
  - `make sync_public_claims && make verify_public_claims`: **PASS**
  - `SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: **0 diff lines**）＆ `make test_verify_regression`（**73/73 passed**）: **PASS**
  - `bash .githooks/pre-commit`: **PASS**
