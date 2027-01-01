---
ID: 1339
種別: Feature
優先度: P1 (High)
カテゴリ: Axiom / Verification / Frontend
ステータス: Closed
完了日: 2027-01-01
---

# [FEAT/ENH] Axiom 篩型契約 DSL (define/verified) ＆ ハイブリッド検証（静的 BCE 封印＋未証明部の自動実行時契約フォールバック） (ID: 1339)

## 1. 概要 / Summary
関数の引数・戻り値に篩型（Refinement Types、例：`(where i (and (>= i 0) (< i (vector-length v))))`）や `:requires` / `:ensures` / `:mode hybrid|strict` を直接記述できる **`(define/verified ...)`** ユーザー DSL を実装した。内蔵ソルバ（[diff_logic.scm](../../../../lib/proteus/axiom/diff_logic.scm)）で静的に証明できた配列・ベクタ・バイトベクタ・文字列アクセス箇所のみ `*proof-seal-cap*` 認証済み `:bounds-checked` シールで封印（`pco-bce` 計上）し、未証明部・境界契約は `:mode hybrid` で軽量実行時ガードへ自動降格（`hybrid-fallback` 計上）、`:mode strict` ではコンパイルエラー（`PROOF-VERIFIED-UNPROVED`）として Fail-Closed 拒否する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-11 多言語フロントエンド ＆ CTFE アーキテクチャ](../../../designs/DSN-33-11-proteus_multilingual_frontend_and_ctfe_architecture.md)
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [Issue #994 (Proteus Proof DSL: totality, theorems & BCE)](../0500-0999/994-implement-proteus-proof-dsl-totality-theorems-and-bce.md)
  - [Issue #1311 (PCO 自動発行↔消費 E2E パイプライン)](./1311-pco-auto-seal-contract-emission-e2e-pipeline.md)
  - [proof_verifier.scm](../../../../src/axiom/proof_verifier.scm)
  - [015_dsl_expander.scm](../../../../src/frontends/scheme/015_dsl_expander.scm)
  - [test_define_verified_refinement.scm](../../../../tests/axiom/test_define_verified_refinement.scm)
- 関連 Issue:
  - [Issue #1342 ((proteus axiom) R7RS 公開 API 統一・タクティク拡充・標準ライブラリ適用)](../../1342-axiom-tactic-and-stdlib-dogfooding-define-total-and-theorems.md)
  - [Issue #1348 (Axiom 信頼境界仕様・段階的検証レベル CLI)](../../1348-axiom-trust-boundary-specification-staged-adoption-and-interactive-diagnostics.md)

---

## 3. 実装内容 / Implementation Summary
- **Branch**: `feat/1339-axiom-define-verified-refinement-types`
- **[proof_verifier.scm](../../../../src/axiom/proof_verifier.scm)**:
  - `*proof-stats*` にスロット 10 `hybrid-fallback` を追加（既存 10 スロット・`export_attestation.scm` の 12 PCO フィールド不変）
  - `proof-parse-define-verified`: `(define/verified (fn (x base-type|(where x pred)) ...) [:requires ...] [:ensures ...] [:mode hybrid|strict] body ...)` パーサ（不正構文は `PROOF-VERIFIED-MALFORMED` で Fail-Closed）
  - `%proof-verified-transform-expr`: `if`/`cond`/`let`/`and`/`lambda` 枝条件を差分制約正規化（`>=`/`>` → `<=`/`<`）しつつ走査し、`vector-ref`/`vector-set!`/`bytevector-u8-ref`/`bytevector-u8-set!`/`string-ref`（および `/checked` 版）を検証
    - 証明成功時: `*proof-seal-cap*` 認証済み `%proof-seal (:bounds-checked)` 封印、`total-proved`/`scheme-bce`/`pco-bce` 加算、`proof-record-verified-fn!` 登録
    - 未証明時（`hybrid`）: `hybrid-fallback` 加算＋軽量実行時境界ガード（`error "contract violation: bounds check failed"`）挿入
    - 未証明時（`strict`）: `PROOF-VERIFIED-UNPROVED` コンパイルエラー報告
    - 偽造 `%proof-seal` / `:bounds-checked`: `PROOF-CWE-807` で Fail-Closed 拒否
  - `proof-expand-define-verified`: `:requires` / `:ensures` ガード統合（`hybrid` 時は実行時事前/事後チェック、`strict` 時は `proof-dl-entails?` 静的検査）
- **[015_dsl_expander.scm](../../../../src/frontends/scheme/015_dsl_expander.scm)**: `define/verified` 構文展開ディスパッチ追加
- **[module_header.scm](../../../../src/core/module_header.scm)**: `proof-parse-define-verified` / `proof-expand-define-verified` エクスポート追加
- **[test_define_verified_refinement.scm](../../../../tests/axiom/test_define_verified_refinement.scm)** & **[test_compiler.mk](../../../../mk/test_compiler.mk)**: 6 グループ単体テスト＋`test_define_verified_refinement` ターゲット・`LINT_SEXPR` 配線

---

## 4. 検証結果 / Verification Results
- `make test_define_verified_refinement`: **22/22 PASS**
  - Test 1: `(where ...)` 篩型で `vector-ref` 静的 BCE 封印（`pco-bce > 0`, `scheme-bce > 0`, `hybrid-fallback == 0`, 0 errors）
  - Test 2: `:requires` で `bytevector-u8-ref` 静的 BCE 封印（`pco-bce > 0`, 0 errors）
  - Test 3: `:mode hybrid` で未証明アクセスが実行時ガードへ降格（`hybrid-fallback > 0`、範囲内成功・範囲外で契約違反捕捉）
  - Test 4: `:mode strict` で未証明アクセスを `PROOF-VERIFIED-UNPROVED` で Fail-Closed 拒否
  - Test 5: 偽造 `:bounds-checked` を `PROOF-CWE-807` で Fail-Closed 拒否（`forged-seals > 0`）
  - Test 6: `:ensures` 事後条件ガード（有効値通過・違反値捕捉）
- `make test_proof_dsl`: **28/28 PASS**（既存 Proof DSL 回帰ゼロ）
- フル 3 段階 `./bootstrap.sh` + `make -j4 jit cng vm`: **PASS**
  - Stage 0a Self-SAST: `0 violation(s)`
  - Stage 0b Proof Contracts & 0-Byte Erasure: PASS
  - Stage 0c Self-DAST & 4-Way Oracle: **83/83 PASS**
  - 全 18 モジュール + `proteus_kernel_stdlib` + 最終 ELF 不動点 `stage2-modular == stage3-modular`（`bin/proteus-boot` SHA-256: `3632bbaf3744863f3946a4fb0543a487e77f80a7eca6a588aa150d7bbd302d9a`, `15,755,392 B`）
- `make verify_kernel_boundary`: **PASS**（0 Layer 1 symbols、`nm zero-embed: bin/proteus=0, bin/proteus-vm=0`、0 upward refs）
- `make sync_public_claims` + `bash .githooks/pre-commit`: **PASS**（`lint_sexpr` 799 ファイル 29/29、ゼロ Gauche、`verify_module_headers` 17/17、R7RS トレーサビリティ、`test_lint_dockerfile` 11/11、Wasm stub 署名一致、Public claims PASS、Markdown link audit 117 ファイル 0 エラー、Pages static PASS）
- `SKIP_STATIC_GATES=1 make test_fast`: **PASS**（`check_scheme_no_diff`: 0 diff lines across 2 Scheme suites）
- `make test_verify_regression`: **73/73 assertions PASS**

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `(define/verified ...)` で静的証明済み添字の境界チェックが PCO 経由で消去され、`--proof-stats` に `pco-bce` として計上される
- [x] 静的証明不可のパスが `:mode hybrid` で安全に実行時契約へ降格し（`hybrid-fallback` 計上）、境界外入力を確実に捕捉する（`:mode strict` ではコンパイルエラー＋診断）
- [x] 偽造 `:bounds-checked` 混入が `PROOF-CWE-807` で Fail-Closed 拒否される
- [x] `make verify_kernel_boundary`、`bash .githooks/pre-commit`（`verify_zero_gauche`・`lint_sexpr` 含む）、`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）、`./bootstrap.sh`（3 段階不動点 `stage2 == stage3`）、`make -j4 jit cng vm` がすべて PASS する
