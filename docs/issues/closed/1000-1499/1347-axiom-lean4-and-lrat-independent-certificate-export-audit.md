---
ID: 1347
種別: Feature
優先度: Medium
ステータス: Closed
---

# [FEAT/ENH] Axiom 外部独立監査向け Proof Certificate 輸出（スタンドアロン LRAT ＆ オプション Lean 4 スケルトン）＋ TCB サイズ・依存ラチェットゲート (ID: 1347)

## 1. 概要 / Summary
非 TCB のスタンドアロン証明証明書エクスポータ（[cert_export.scm](../../../../src/axiom/cert_export.scm)）および TCB サイズ・禁止シンボル監査ラチェット（[verify_tcb_ratchet.scm](../../../../scripts/verify_tcb_ratchet.scm)）を実装し、TCB カーネル非膨張・ゼロ外部 Lean 4 依存を維持したまま外部独立監査基盤を構築した。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #1038 (TCB Kernel 分離 ＆ define-obs-spec)](./1038-split-proof-verifier-tcb-kernel-and-add-define-obs-spec.md)
  - [Issue #1058 (Minimal LRAT Checker 分離)](./1058-split-bv-solver-into-untrusted-search-and-minimal-lrat-checker.md)
  - [Issue #1059 (4-Stage Proof Audit & Vacuous Precondition Checks)](./1059-implement-4-stage-proof-audit-and-vacuous-precondition-checks.md)
- 関連 Issue:
  - [Issue #1328 (Proof-Carrying ABI マニフェスト)](./1328-proof-carrying-abi-attestation-manifest-export.md)
  - [Issue #1348 (Axiom 信頼境界仕様・段階的検証レベル CLI)](../../1348-axiom-trust-boundary-specification-staged-adoption-and-interactive-diagnostics.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [cert_export.scm](../../../../src/axiom/cert_export.scm)（新規・非 TCB） — 決定論的 DIMACS `.cnf` ＋ テキスト `.lrat` シリアライザ／パーサ／再検証器、Lean 4 `BitVec 64` スケルトン生成器、CWE-22 安全パス検査
- [x] [sources.mk](../../../../mk/sources.mk) ＆ [build_manifest.sexp](../../../../scripts/build_manifest.sexp) ＆ [module_header.scm](../../../../src/core/module_header.scm) — `compiler_base_proof` 配線（`check-manifest` ドリフト 0 件）・公開シンボル 7 件エクスポート
- [x] [verify_tcb_ratchet.scm](../../../../scripts/verify_tcb_ratchet.scm)（新規） — 4 コア TCB ファイル行数上限（`1473/1600`）＆禁止シンボル監査ラチェット
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk) — `verify_tcb_ratchet` / `test_cert_export_and_tcb_ratchet` ターゲット・`LINT_SEXPR` 配線
- [x] [test_cert_export_and_tcb_ratchet.scm](../../../../tests/axiom/test_cert_export_and_tcb_ratchet.scm)（新規） — **28/28 PASS**

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1347-axiom-cert-export-and-tcb-ratchet`

### 4.1 セキュリティ・TCB 不変条件（CWE-22 / CWE-345 / CWE-400）
- `src/axiom/cert_export.scm` は非 TCB 層に配置し、`lrat_checker.scm` / `obs_spec.scm` / `kernel.scm` / `security_check.scm` への新規依存・I/O・CLI 追加ゼロ。
- ファイル出力 API は `%proof-safe-io-path?` を必須化し、`..` / シェルメタ文字を Fail-Closed 拒否（CWE-22）。
- 1 行改ざん `.lrat` および不正テキストを `AXIOM-CERT-FAIL` で Fail-Closed 拒否（CWE-345）。
- ビルド時 Lean 4 / 外部ソルバ依存完全ゼロ。

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `make test_cert_export_and_tcb_ratchet`（**28/28 PASS**）で DIMACS `.cnf` + `.lrat` 決定論的出力・CDCL 生成 LRAT ラウンドトリップ再検証・1 行改ざん Fail-Closed・CWE-22 拒否・Lean 4 `BitVec 64` スケルトン出力を実証
- [x] `make verify_tcb_ratchet`（`total=1473/1600 lines, 0 forbidden symbols`）PASS、注入禁止シンボル（`eval`/`bv-search-solve`/`open-output-file`）および行数上限超過を Fail-Closed 検出
- [x] `make verify_kernel_boundary`・`make verify_zero_gauche`・`make lint_sexpr`（807 ファイル）・`check-manifest`（0 drift）PASS
- [x] `SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）・`./bootstrap.sh`（Stage 0a 0 violations, 0c **83/83**, `stage2-modular == stage3-modular` SHA-256: `11fbc724d40cc9f4c24bc831b26efeff20f5b0cc480b1133720f76a31ec83449`, `15,862,848 B`）・`bash .githooks/pre-commit`・`make test_verify_regression`（**73/73 PASS**）PASS

---

## 6. 完了記録 / Verification Results (2027-01-01)
- `make verify_tcb_ratchet`: **PASS** (`total=1473/1600 lines, 0 forbidden symbols`)
- `make test_cert_export_and_tcb_ratchet`: **28/28 PASS**
- `./build/proteus-build check-manifest`: **PASS** (0 drift)
- `./bootstrap.sh && make -j4 jit cng vm && make sync_public_claims`: **PASS**（`bin/proteus-boot` SHA-256: `11fbc724d40cc9f4c24bc831b26efeff20f5b0cc480b1133720f76a31ec83449`）
- `make verify_kernel_boundary verify_zero_gauche`: **PASS**
- `bash .githooks/pre-commit`: **PASS**（S 式 807 ファイル, R7RS 202 `.sld` / 86 `.scm`, markdown links 110 ファイル 0 errors）
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: 0 diff）
- `make test_verify_regression`: **73/73 PASS**
