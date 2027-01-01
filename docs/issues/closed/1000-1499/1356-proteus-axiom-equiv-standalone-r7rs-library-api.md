---
ID: 1356
種別: Feature
優先度: High
ステータス: Closed
完了日: 2027-01-01
---

# [FEAT/ENH] (proteus axiom equiv) R7RS 汎用スタンドアロンライブラリ化（lib/proteus/axiom/equiv.sld・verify-lir-equiv / optimize-with-oracle 公開 API） (ID: 1356)

## 1. 概要 / Summary
`src/axiom/equiv/` の等価性検証エンジンをコード重複ゼロ（SSOT `(include ...)` 構造）のまま R7RS-small 準拠ライブラリ **`(proteus axiom equiv)`**（[equiv.sld](../../../../lib/proteus/axiom/equiv.sld)）として公開し、統合ファサード（`verify-lir-equiv`, `optimize-with-oracle`, `make-equiv-certificate`）を提供した。TCB 内部ケイパビリティ（`*proof-seal-cap*` / `proof-make-seal` / `axiom-equiv-seal!`）は非エクスポートで完全に隔離されている。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 実行可能意味論 ＆ 翻訳検証アーキテクチャ](../../../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
  - [proof.sld](../../../../lib/proteus/axiom/proof.sld)
  - [equiv.sld](../../../../lib/proteus/axiom/equiv.sld)
  - [kernel.scm](../../../../src/axiom/equiv/kernel.scm)
- 関連 Issue:
  - [Issue #1342 ((proteus axiom) R7RS 公開 API 統一・タクティク拡充・標準ライブラリ適用)](./1342-axiom-tactic-and-stdlib-dogfooding-define-total-and-theorems.md)
  - [Issue #1361 (自律 AI スーパーオプティマイザ CLI ＆ optimize-with-oracle 反復ループ)](../../1361-axiom-equiv-autonomous-superopt-cli-and-oracle-repair-loop.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [x] [equiv.sld](../../../../lib/proteus/axiom/equiv.sld)（新規：R7RS `(proteus axiom equiv)` 公開ライブラリ定義）
- [x] [equiv_compat.scm](../../../../lib/proteus/axiom/equiv_compat.scm)（新規：純粋 R7RS 64-bit 互換シム・Fail-Closed フック・軽量 LIR プレフィルタ VM）
- [x] [equiv_api.scm](../../../../lib/proteus/axiom/equiv_api.scm)（新規：`verify-lir-equiv` / `optimize-with-oracle` / `make-equiv-certificate` 統合ファサード）
- [x] [test_compiler.mk](../../../../mk/test_compiler.mk)（`test_proteus_axiom_equiv_lib` 登録）
- [x] [test_proteus_axiom_equiv_lib.scm](../../../../tests/axiom/test_proteus_axiom_equiv_lib.scm)（新規：10 アサーション）
- [x] [test_proteus_axiom_equiv_lib.sh](../../../../tests/axiom/test_proteus_axiom_equiv_lib.sh)（新規：5 モード E2E ＋ ケイパビリティ隔離検証）
- コア TCB 4 ファイル・コンパイラ本体 `src/` は無変更（`verify_tcb_ratchet`: `total=1473/1600 lines, 0 forbidden symbols`）。

---

## 4. 実装内容 / Implementation Summary
Branch: `feat/1356-proteus-axiom-equiv-r7rs-library`

1. **[equiv.sld](../../../../lib/proteus/axiom/equiv.sld)**: `;;; Traceability: docs/ref_r7rs_compliance.md` ヘッダ付きで `src/axiom/equiv/{obs_spec,normalize,lrat_checker,bv_search,bv_solver,symexec,security_check,kernel,prefilter}.scm` を SSOT `include`。`*proof-seal-cap*` / `proof-make-seal` / `axiom-equiv-seal!` を非エクスポート（CWE-807/269）。
2. **[equiv_compat.scm](../../../../lib/proteus/axiom/equiv_compat.scm)**: 順次評価系（VM / CNG / Interpreter）および AOT 双方で事前定義される純粋 R7RS 64-bit 演算・`lir-op-arity-ok?`・`xmm-name->index`・`lir-register-proof-seal-validator!`・Fail-Closed フック・`%lir-program` 対応軽量 LIR VM を実装。
3. **[equiv_api.scm](../../../../lib/proteus/axiom/equiv_api.scm)**: `verify-lir-equiv`（8 ベクタ高速プレフィルタ → TCB `axiom-equiv-verify`、失敗時 `(diagnostic ...)`＋具体反例返却）、`optimize-with-oracle`（`max-iters` `[1, 64]` クランプ・CWE-400 Fail-Closed）、`make-equiv-certificate` を実装。

> 補足知見: `bin/proteus` 既定 Tiered JIT モードで `axiom-vm-prefilter` が `num-vectors >= 16` でセグフォールトする既存挙動（`--no-jit` / `proteus-vm` / `--mode=cng` / AOT ELF はすべて `n=16` PASS）を確認したため、`verify-lir-equiv` の既定プレフィルタ件数を `8` に調整し全 5 モードで安定動作を確認。

---

## 5. 検証結果 / Verification Results (DoD)
- [x] `make test_proteus_axiom_equiv_lib`: **8/8 チェック PASS**（`--no-jit` / `proteus-vm` / `--mode=cng` / `bin/proteus` Tiered JIT / `bin/proteus build` AOT ELF の全 5 モード各 **10/10 PASS** ＋ 静的・実行時 `*proof-seal-cap*` 非公開検証 PASS）
- [x] `make test_r7rs_traceability`: **PASS**（203 `.sld` / 86 `.scm`）
- [x] `make verify_tcb_ratchet`: **PASS**（`total=1473/1600 lines, 0 forbidden symbols`）
- [x] `make verify_kernel_boundary`: **PASS**（`bin/proteus=0`, `bin/proteus-vm=0`, 0 upward refs）
- [x] `make verify_zero_gauche`: **PASS**
- [x] `make lint_sexpr`: **PASS**（808 ファイル均衡）
- [x] `SKIP_STATIC_GATES=1 make test_fast` / `make test_verify_regression` / `bash .githooks/pre-commit`: 完了後確認
- `src/` 無変更のため `bin/proteus-boot` は変更なし（再ブートストラップ不要）。
