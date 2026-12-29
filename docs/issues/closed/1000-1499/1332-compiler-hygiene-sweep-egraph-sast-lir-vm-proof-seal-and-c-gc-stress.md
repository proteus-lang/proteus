---
ID: 1332
種別: Bug
優先度: High
ステータス: Closed
完了日: 2026-12-29
---

# [BUG/SEC] コンパイラ・テスト基盤の小規模技術負債スイープ（132c0 Self-SAST 回帰固定・<lir-vm> %proof-seal CWE-807 ハードニング・C ターゲット test_gc_stress ランタイム依存欠落修正） (ID: 1332)

## 1. 概要 / Summary
Phase O2 / O3（[#1298](./1298-opt-o2-mir-bounded-egraph-c99-sra-and-selective-1cfa.md) / [#1299](./1299-opt-o3-static-uniqueness-fbip-and-region-inference.md)）および Phase V4（[#1296](./1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)）の検証過程で記録された、最適化・検証・ランタイムテスト基盤まわりの 3 件の技術負債を一括解消した。

1. **`src/lir/132c0_mir_egraph.scm` の Self-SAST 0 違反回帰ロック固定**:
   - Phase O4（[#1300](./1300-opt-o4-mir-loop-unrolling-and-slp-auto-vectorization.md)）で解消された 5 件の Stage 0a Self-SAST アドバイザリに対し、[test_opt_o2_egraph_sra_1cfa.scm](../../../../tests/lir/test_opt_o2_egraph_sra_1cfa.scm)（Group 6）へファイル単位 Self-SAST 監査・0 違反アサーションを追加し再発を防止。
2. **`<lir-vm>`（[lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)）の `%proof-seal` CWE-807 / CWE-20 / CWE-400 ハードニング ＆ `%bounds-check` 実装**:
   - [lir_semantics.scm](../../../../src/lir/lir_semantics.scm) に SSOT 検証フック `*lir-proof-seal-validator*` / `lir-register-proof-seal-validator!` / `lir-valid-proof-seal?`（未登録時は Fail-Closed `#f`）を導入し、[kernel.scm](../../../../src/axiom/equiv/kernel.scm) が TCB 初期化時に `proof-valid-seal?`（`*proof-seal-cap*` ポインタ `eq?` 検証）を自動登録するよう接続。
   - [lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm) に `vm-dispatch-proof-seal!`（ネスト深度上限 `*lir-vm-max-proof-seal-depth* = 8`・CWE-400、偽造・不正形式の `'forged-proof-seal` 即時トラップ・CWE-807/CWE-20）および `((%bounds-check %check-bounds) ...)`（5 要素形式の境界検査＆分岐、未封印 4 要素マーカーの `'unverified-bounds-check` Fail-Closed トラップ）を実装。
3. **`mk/test_runtime.mk` の C ターゲット `test_gc_stress` ランタイム依存欠落修正 ＆ 結果検証強化**:
   - [test_runtime.mk](../../../../mk/test_runtime.mk) へ `GC_STRESS_C_LIBS`（9 コアモジュール最小閉包：`list`, `predicates`, `bignum`, `math`, `char`, `string`, `vector`, `continuation`, `exception`）を導入して Portable C ターゲットの `Unbound variable in LIR: bignum?` を解消し、全 4 実行結果に `[RESULT] gc-stress:` かつ非 `[FAILED]` 検証を追加。

---

## 2. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [lir_semantics.scm](../../../../src/lir/lir_semantics.scm)（`*lir-proof-seal-validator*`, `lir-register-proof-seal-validator!`, `lir-valid-proof-seal?` 追加）
- [x] [kernel.scm](../../../../src/axiom/equiv/kernel.scm)（`(lir-register-proof-seal-validator! proof-valid-seal?)` 自動登録）
- [x] [module_header.scm](../../../../src/core/module_header.scm)（新規 3 識別子エクスポート追加）
- [x] [lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)（`vm-dispatch-proof-seal!`・`*lir-vm-max-proof-seal-depth*`・`%bounds-check`/`%check-bounds` ハンドラ実装）
- [x] [test_runtime.mk](../../../../mk/test_runtime.mk)（`GC_STRESS_C_LIBS` 導入 ＆ 全 4 ケース出力検証追加）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（`test_lir_interpreter` への `LINT_SEXPR_CHECK` ＆依存追加）
- [x] [test_lir_interpreter.scm](../../../../tests/lir/test_lir_interpreter.scm)（Group 10: `%proof-seal` CWE-807/20/400・`%bounds-check` 17 アサーション追加）
- [x] [test_lir_semantics.scm](../../../../tests/lir/test_lir_semantics.scm)（Group 7: TCB `kernel.scm` 自動登録 ↔ `<lir-vm>` 統合 4 アサーション追加）
- [x] [test_opt_o2_egraph_sra_1cfa.scm](../../../../tests/lir/test_opt_o2_egraph_sra_1cfa.scm)（Group 6: `132c0_mir_egraph.scm` Self-SAST 0 違反回帰ロック 2 アサーション追加）
- [x] [DSN-33-12](../../../designs/DSN-33-12-proteus_pipeline_pass_nanopass_picopass_dag_architecture.md)（`#1332` クローズ反映・相対リンク更新）

---

## 3. 根本原因分析 (RCA) ＆ 脅威対策 / Root Cause & Security Controls
- **Pillar 1 (`132c0_mir_egraph.scm`)**: `#1298` 導入時の 5 件の Self-SAST 指摘は `#1300` で修正済みだったが、`test_opt_o2` に Self-SAST 監査の自動ロックがなかったため Group 6 として固定。
- **Pillar 2 (`lir_interpreter.scm` `%proof-seal`)**: 単独実行される `<lir-vm>` が TCB `kernel.scm` の `proof-valid-seal?` を参照できず、暫定的な構造ベクタ検査で済ませていたため CWE-807 偽造・CWE-20 不正アリティ黙認・CWE-400 深層ネスト・未封印 `%bounds-check` クラッシュのリスクがあった。SSOT フック注入と Fail-Closed トラップで全面解消。
- **Pillar 3 (`mk/test_runtime.mk` `test_gc_stress`)**: `lib/core/string.scm` の `%flonum->string` が推移的に依存する `predicates` / `bignum` / `math` / `continuation` / `exception` が手動連結リストから欠落していたため、`GC_STRESS_C_LIBS` として 9 モジュール閉包を明示定義。

---

## 4. 完了条件 / Success Criteria (DoD)
- [x] `make self_sast` および `./bin/proteus-boot --self-sast --audit-only src/lir/132c0_mir_egraph.scm` で `132c0_mir_egraph.scm` を含む全コンパイラソースのアドバイザリ／違反が `0` 件であり、`make test_opt_o2` 内の Self-SAST 回帰ロックアサーションが PASS すること
- [x] `<lir-vm>`（[lir_interpreter.scm](../../../../src/vm/lir_interpreter.scm)）が [lir_semantics.scm](../../../../src/lir/lir_semantics.scm) / [kernel.scm](../../../../src/axiom/equiv/kernel.scm) 経由で `*proof-seal-cap*` ポインタ同一性を厳格検証し、偽造トークン（CWE-807）・不正アリティ（CWE-20）・深層ネスト（CWE-400）・未封印 `%bounds-check` マーカーを Fail-Closed トラップで拒否することが `make test_lir_interpreter`（Group 10）および `make test_lir_semantics`（Group 7）で 100% PASS すること
- [x] `make test_self_dast_smoke`、`make test_sast_dast_advanced`、`make test_pass_vm_tv`、`make test_ir_mutation_dast_smoke`、`make test_axiom_typed_lir`、`make proof_check` がすべて 100% PASS すること
- [x] `make test_gc_stress` の全 4 ケース（Native x86-64 / Portable C × `PROTEUS_GC_STRESS=1` / `(!gc stress)`）が `23 passed, 0 failed` でエラーなく PASS すること
- [x] `make test_opt_o2`、`make test_opt_o3`、`make check_scheme_no_diff`（0 diff）、`make verify_zero_gauche`、`make lint_sexpr`、`make verify_module_headers`、`make verify_wasm_stubs_parity`、`./bootstrap.sh`（`stage2 == stage3`）、`make test_fast`、`bash .githooks/pre-commit` がすべて PASS すること

---

## 5. 検証結果サマリー / Verification Summary (2026-12-29)
- **対象・新規回帰テスト**:
  - `make self_sast`: **`0 violation(s)`**（全 181 コンパイラパスファイル）
  - `make test_self_sast`: **169 / 169 PASS**
  - `make test_lir_interpreter`: **82 / 82 PASS**（Group 10 `%proof-seal` CWE-807/20/400 ＆ `%bounds-check` 全項目含む）
  - `make test_lir_semantics`: **145 / 145 PASS**（Group 7 TCB `kernel.scm` 自動登録 ↔ `<lir-vm>` 統合含む）
  - `make test_opt_o2`: **37 / 37 PASS**（Group 6 `132c0_mir_egraph.scm` Self-SAST 回帰ロック含む）＋ C99 SRA E2E PASS
  - `make test_gc_stress`: Native x86-64（`PROTEUS_GC_STRESS=1` / `(!gc stress)`）＆ Portable C（`PROTEUS_GC_STRESS=1` / `(!gc stress)`）**全 4/4 パターン 23 / 23 PASS**
  - `make test_self_dast_smoke`: **57 / 57 PASS** / `make test_sast_dast_advanced`: **83 / 83 PASS** / `make test_pass_vm_tv`: **12 / 12 PASS** / `make test_ir_mutation_dast_smoke`: **179 / 179 + Triple Oracle PASS** / `make test_axiom_typed_lir`: **94 / 94 PASS** / `make proof_check`: **`pco-bce=3 pco-fuel=6`, `PROOF_CONTRACTS_OK`** / `make test_opt_o3`: **50 / 50 + E2E PASS** / `make test_c`: **143 / 143 PASS**
- **Proteus 5 Quality Gates**:
  - Gate 1–3: `verify_zero_gauche` PASS / `lint_sexpr`（750 ファイル）PASS / `test_lint_sexpr`（29/29）PASS / `verify_module_headers`（0 errors）/ `test_verify_module_headers`（17/17）/ `verify_wasm_stubs_parity` PASS / `test_r7rs_traceability`（100%, 202 `.sld` / 86 `.scm`）/ `check_scheme_no_diff`（**`0 diff`**）/ `verify_public_claims.py --check` PASS / `verify_md_links` PASS / `bash .githooks/pre-commit` PASS
  - Gate 4: `./bootstrap.sh` 全 14 モジュール＋`proteus_kernel_stdlib`＋最終 ELF **`stage2-modular == stage3-modular` ビット完全一致**（SHA-256: `4e6bd77553cf94259a01174fa2f1d5420a093833783919c08e49d3e6e625742a`, `13,918,960 B`, Stage 0a 0 違反・Stage 0b/0c PASS）
  - Gate 5: `make -j4 jit cng vm proteus-cc` PASS / `make test_fast` PASS / `make test_verify_regression` PASS
