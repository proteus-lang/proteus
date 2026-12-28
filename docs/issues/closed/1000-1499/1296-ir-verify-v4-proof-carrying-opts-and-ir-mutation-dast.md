---
ID: 1296
種別: Feature
優先度: Low
ステータス: Closed
完了日: 2026-12-28
---

# [FEAT/ENH] IR 検証 Phase V4: Axiom Proof-Carrying 最適化（%proof-seal 消費 BCE/Fuel/エイリアス除去）＆ 構造認識 IR 直接ミューテーション DAST (ID: 1296)

## 1. 概要 / Summary
検証結果をそのまま最適化性能と自動バグ発見力へ還元する **Proof-Carrying 最適化（PCO）** と **構造認識 IR 直接ミューテーション DAST** を導入した（IR 検証 **Phase V4**）。

コードベース実態調査で確認された既存資産とギャップは以下のとおりであった。
- **既存 Axiom 基盤**: [kernel.scm](../../../../src/axiom/equiv/kernel.scm) は偽造不能トークン `*proof-seal-cap*`（`proof-make-seal`・`proof-valid-seal?`・`proof-seal-has-attr?`・`axiom-forged-ast?`）を排他所有し、[typed_lir.scm](../../../../src/axiom/typed_lir.scm) は `define-lir-contract`・`AXIOM-MEETS-003`・`'(:meets-verified :bounds-checked)` 封印発行を備え、[proof_verifier.scm](../../../../src/axiom/proof_verifier.scm) は `PROOF-CWE-807` 防御を実装済み。
- **解消したギャップ 1（消費側実装）**: [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm) および [133d_lir_c99_opt.scm](../../../../src/lir/133d_lir_c99_opt.scm) における `%proof-seal` / `define-lir-contract` の消費フック（`:bounds-checked`・`non-overlapping?`・`:terminating`・`:meets-verified`）を実装し、`[proof-stats]` カウンタへ反映。
- **解消したギャップ 2（IR 直接変異ファザ＆シュリンカ整備）**: ソース生成型ファザに加え、LIR を直接変異させる 4 種の型保存ミューテータ・`<lir-vm>` 実行カウント利用 EMI 分岐注入・DDMin 構造認識デルタシュリンカ（スタンドアロン最小 `.scm` 回帰出力付き）を [test_ir_mutation_dast.scm](../../../../tests/lir/test_ir_mutation_dast.scm) および [fuzz_lir_differential.scm](../../../../tests/lir/fuzz_lir_differential.scm) に実装。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§8, §11.6 ロードマップ同期完了）
- 前提 Issue:
  - [Issue #1294 (Phase V2: MIR/LIR 事後チェッカー＆実パス→Axiom 自動検証ブリッジ)](./1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)
  - [Issue #1295 (Phase V3: HIR 盲点の解消＆C99 sema 型付き AST / Self-SAST 監査)](./1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)

---

## 3. セキュリティ・脅威モデル・制約 / Security, Threat Model & Constraints

| 脅威ベクトル / CWE | 対象 | 必須防御策 / Fail-Closed 規約 |
| :--- | :--- | :--- |
| **CWE-807**（偽造証明に基づく安全性チェック除去） | PCO 消費側（`132c` / `133d`） | `*proof-seal-cap*` による `proof-valid-seal?` 検証を必須化し、偽造 `(%proof-seal fake-cap ...)` や未封印の生 `:bounds-checked` / `non-overlapping?` / `:terminating` / `:meets-verified` 属性は最適化実行前に `PROOF-CWE-807` / `AXIOM-MEETS-003` で Fail-Closed 拒否する。 |
| **CWE-758**（不健全な変異による誤判定） | IR 直接ミューテータ・シュリンカ | 変異は型・定義支配・フラグ生存窓・未定義動作非導入を保存する変換（SSA ブロック分割・EMI 分岐注入・レジスタ圧力攪乱・代数恒等式注入）に限定し、`<lir-vm>` とネイティブ実行の差分のみで判定する。 |
| **CWE-400**（ファジング／シュリンク無限ループ） | `test_ir_mutation_dast.scm` | 決定論 PRNG シード（`20261228`）・反復回数上限（`24`）・Fuel 上限（`50000`）・シュリンクステップ上限（`200`）を強制する。 |
| **カーネル境界・Wasm・自己ホスティング制約** | 全変更ファイル | `nm zero-embed: 0`、`proteus-codegen-preview.wasm < 7.50 MiB`、`proteus-compiler.wasm < 10.00 MiB`、`verify_wasm_stubs_parity`、`check_scheme_no_diff`（`0 diff`）、`lint_sexpr`、`verify_zero_gauche`、`BOOTSTRAP_JOBS=2 ./bootstrap.sh`（`stage2 == stage3`）を厳守。 |

---

## 4. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [proof_verifier.scm](../../../../src/axiom/proof_verifier.scm)（`*proof-stats*` 6→10 拡張、`pco-bce`/`pco-alias`/`pco-fuel`/`pco-meets` 追加、Fail-Closed 検証器 `pco-validate-ir-seals`・`pco-fn-disjoint-base-pairs` 等追加）
- [x] [module_header.scm](../../../../src/core/module_header.scm) / [c_driver_module_header.scm](../../../../src/core/c_driver_module_header.scm)（PCO・`typed_lir` 境界シンボル export）
- [x] [132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm)（`non-overlapping?` LICM 巻き上げ、`mir-pco-optimize`、Fail-Closed 検証統合）
- [x] [133d_lir_c99_opt.scm](../../../../src/lir/133d_lir_c99_opt.scm)（`lir-pco-optimize` / `lir-ebb-heap-cse-body-for-fn` の `non-overlapping?` 転送・4 属性消費・Fail-Closed 検証統合）
- [x] [test_axiom_typed_lir.scm](../../../../tests/axiom/test_axiom_typed_lir.scm)（Group 6: PCO 正例＆`[proof-stats]`、Group 7: CWE-807 偽造/未封印 Fail-Closed 負例）
- [x] [fuzz_lir_differential.scm](../../../../tests/lir/fuzz_lir_differential.scm)（Group 8: 構造認識変異 LIR 4 種追加）
- [x] [test_ir_mutation_dast.scm](../../../../tests/lir/test_ir_mutation_dast.scm)（新規：型保存 IR 直接ミューテータ 4 種・`<lir-vm>` 実行カウント利用 EMI・DDMin デルタシュリンカ・故障注入自己テスト）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) / [Makefile](../../../../Makefile)（`test_ir_mutation_dast_smoke` ターゲット・`lint_sexpr` 登録）
- [x] [DSN-33-42](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)（§8 および §11.6 ロードマップ表を V1〜V4 完了状態へ同期）

---

## 5. 実装内容 / Implementation Summary
- **Step 5.1**: [proof_verifier.scm](../../../../src/axiom/proof_verifier.scm) の `*proof-stats*` を既存 6 キー互換のまま `pco-bce`・`pco-alias`・`pco-fuel`・`pco-meets` へ拡張し、[132c_mir_ssa_opts.scm](../../../../src/lir/132c_mir_ssa_opts.scm) / [133d_lir_c99_opt.scm](../../../../src/lir/133d_lir_c99_opt.scm) へ `*proof-seal-cap*` 検証済み PCO 消費フックを実装。非封印・未契約コードでは即座にスキップし、`check_scheme_no_diff` `0 diff` を維持。
- **Step 5.2**: [test_axiom_typed_lir.scm](../../../../tests/axiom/test_axiom_typed_lir.scm) に Group 6（4 種 PCO 正例＋負対照＋`[proof-stats]` 検証）と Group 7（偽造 `(%proof-seal fake-cap ...)` および未封印生属性の `PROOF-CWE-807` / `AXIOM-MEETS-003` Fail-Closed 拒否検証）を追加。
- **Step 5.3**: [test_ir_mutation_dast.scm](../../../../tests/lir/test_ir_mutation_dast.scm) を新規作成（フラグ生存窓安全な 4 種ミューテータ・`<lir-vm>` 実行カウントプロファイラ・有界 24 回差動ファジング・DDMin デルタシュリンカ・`build/ir_mutation_dast/minimal_repro.scm` 出力・故障注入自己テスト：`>= 30` 命令 → **`3` 命令** へ縮約）し、[fuzz_lir_differential.scm](../../../../tests/lir/fuzz_lir_differential.scm) に Group 8 を追加、`make test_ir_mutation_dast_smoke`（ネイティブ x86-64 突合付き）を配線。
- **Step 5.4**: [DSN-33-42](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) §8 / §11.6 ロードマップ表を Phase V1〜V4（`#1293`〜`#1296`）完了状態へ同期。

---

## 6. 完了条件 / Success Criteria (DoD)
- [x] `132c_mir_ssa_opts.scm` / `133d_lir_c99_opt.scm` が検証済み `%proof-seal` / `define-lir-contract`（`:bounds-checked`・`non-overlapping?`・`:terminating`・`:meets-verified`）を消費して最適化し、`[proof-stats]` カウンタに反映されること
- [x] 偽造 `%proof-seal` / 未封印生属性の Fail-Closed 負例（`PROOF-CWE-807` / `AXIOM-MEETS-003`）が 100% PASS すること
- [x] `make test_ir_mutation_dast_smoke`（スモーク＋故障注入自己テスト `<= 12` 命令縮約）が 100% PASS すること
- [x] [DSN-33-42](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) §8 ロードマップ表が V1〜V4 と同期されること
- [x] 必須品質ゲート一式：`make verify_kernel_boundary` / `make verify_compiler_kernel_boundary`（`nm zero-embed: 0`）、`make verify_wasm_stubs_parity`、`make test_proteus_codegen_preview_wasm_e2e`（`< 7.50 MiB`）、`make test_proteus_compiler_wasm_e2e`（`< 10.00 MiB`）、`make check_scheme_no_diff`（`0 diff`）、`make lint_sexpr`、`make verify_zero_gauche`、`BOOTSTRAP_JOBS=2 ./bootstrap.sh`（`stage2 == stage3`）が PASS すること

---

## 7. 検証結果サマリー / Verification Summary

| 検証項目 | 結果 | 主な観測値 |
| :--- | :---: | :--- |
| `make test_axiom_typed_lir` | **PASS** | `78/78`（Group 6 PCO 正例＋`[proof-stats]`、Group 7 CWE-807 Fail-Closed） |
| `make test_ir_mutation_dast_smoke` | **PASS** | `61/61`、故障注入縮約 `>= 30 -> 3` 命令（`minimal_repro.scm`）、x86-64 突合 `expected=42 actual=42` |
| `make test_axiom_kernel` / `test_axiom_equiv_of_meets` | **PASS** | `42/42` / `16/16` |
| `make test_fuzz_lir` | **PASS** | `66/66`（Group 8 変異 LIR 4 種含む x86-64 vs C99 完全一致） |
| `make verify_zero_gauche` / `lint_sexpr` / `test_lint_sexpr` / `test_r7rs_traceability` | **PASS** | ゼロ Gauche、`702` files balanced、`27/27`、`202 .sld` / `86 .scm` 100% |
| `BOOTSTRAP_JOBS=2 ./bootstrap.sh` | **PASS** | Stage 0a `0 violation(s)`、Stage 0b `[proof-stats]` & 0-byte erasure、Stage 0c `49/49`、全 14 モジュール & `stage2-modular == stage3-modular` SHA-256 `ce36f31355c130c63bdb612f7a83874cda1090852053971e3f57841186ebbf15`（`bin/proteus-boot` `12,558,128 B`） |
| `make proof_check` | **PASS** | `PROOF_CONTRACTS_OK`、`[proof-stats] ... pco-bce=0 pco-alias=0 pco-fuel=0 pco-meets=0` |
| `make sync_public_claims && verify_public_claims.py --check` | **PASS** | `fib_30=1.81 ms`, `loop_10m=0.31 ms`, `ELF=11,400 B` |
| `make test_ir_verify_fast` / `test_ir_verify_v2_bridge` / `test_hir_verify_v3` / `test_c99_sema_sast_v3` | **PASS** | `25/25` / `38/38` / `26/26` / `17/17` |
| `make test_post_pass_checkers` / `test_self_sast` / `self_sast` | **PASS** | `32/32` / `37/37` / `0 violation(s)` |
| `make verify_kernel_boundary` / `verify_compiler_kernel_boundary` | **PASS** | `nm zero-embed: bin/proteus=0, bin/proteus-vm=0` |
| `make verify_wasm_stubs_parity` / `check_scheme_no_diff` | **PASS** | `21`/`30`/`3` stubs + `11` slim passes / `0 diff`（baseline `da9908e`） |
| `make test_proteus_codegen_preview_wasm_e2e` | **PASS** | `7/7`、`7,531,550 B`（`7.18 MiB < 7.50 MiB`, `imports=4`） |
| `make test_proteus_compiler_wasm_e2e` | **PASS** | `12/12`、`9,313,712 B`（`8.88 MiB < 10.00 MiB`, `imports=4`） |
| `make test_c99_large_tu_budget` | **PASS** | `rss=329MB`, `time=3302ms`, `-j4 sum_rss=1316MB`, `CWE-400=323ms/158MB`, `O(1)=20ms` |
| `bash .githooks/pre-commit` | **PASS** | 全フック通過 |
