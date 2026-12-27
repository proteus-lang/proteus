---
ID: 1293
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] IR 検証 Phase V1: 既存 Self-SAST / Self-DAST / Axiom スイートの CI 必須化・test_self_dast ゼロ Gauche 化および --verify-ir=fast|full 統合 CLI (ID: 1293)

## 1. 概要 / Summary
[DSN-33-42](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md) に基づく検証基盤の「孤立した高級検査器」状態を解消し、既存の Self-SAST / Self-DAST / Axiom 資産を **毎回確実に効く防波堤** へ統合する（IR 検証 **Phase V1**）。

- **CI 必須ゲート統合**: [.github/workflows/ci.yml](../../.github/workflows/ci.yml) に `test_self_sast`、`self_sast`、`test_pass_vm_tv`、`test_peephole_exhaustive`、`proof_check`、Axiom 全スイート（`test_axiom_kernel` / `test_axiom_simulation` / `test_axiom_security_check` / `test_axiom_typed_lir` / `test_axiom_bv_solver` / `test_axiom_audit`）、および軽量シード数の `test_csmith_emi_diff` を組み込む。
- **`test_self_dast.scm` のゼロ Gauche 化**: [test_self_dast.scm](../../tests/compiler/test_self_dast.scm) に残存する `(cond-expand (gauche ...))` ホスト依存を Proteus ネイティブ実行へ置換し、`gosh` 非存在環境で動作する `make test_self_dast_smoke` を CI 常設化する。
- **3 階層統合検証プロファイル CLI**: 大型 TU の RSS 予算（`#1278`）および `./bootstrap.sh` 速度を損なわないよう、[driver.scm](../../src/driver/driver.scm) と [c_driver.scm](../../src/driver/c_driver.scm) に統合フラグを追加する。
  - `--verify-ir=fast`: 常時実行可能な O(N) 検査（`verify-c99-ast` + `verifier-level 2` + `self-sast` + `validate-lir` + `LIR-FRAME`）
  - `--verify-ir=full`: 上記に加え `--verify-each-pass-vm` と `axiom-security-check` を有効化
- **回帰ターゲット追加**: 代表的な Scheme / C99 回帰テストを `--verify-ir=fast` で実行する Make ターゲット（例: `test_ir_verify_fast`）を整備する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [DSN-33-42 LIR 形式意味論・参照 VM・内蔵 SAST/DAST ＆ 証明検証器（Axiom）統合設計書](../designs/DSN-33-42-proteus_lir_executable_semantics_and_translation_validation_architecture.md)
- 後続 Issue:
  - [Issue #1294 (Phase V2: MIR/LIR 事後チェッカー＆実パス→Axiom 自動検証ブリッジ)](./1294-ir-verify-v2-mir-lir-post-checkers-and-axiom-pass-bridge.md)
  - [Issue #1295 (Phase V3: HIR 盲点の解消＆C99 sema 型付き AST / Self-SAST 監査)](./1295-ir-verify-v3-hir-invariants-and-c99-sema-sast-audit.md)
  - [Issue #1296 (Phase V4: Axiom Proof-Carrying 最適化＆IR 直接ミューテーション DAST)](./1296-ir-verify-v4-proof-carrying-opts-and-ir-mutation-dast.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [ci.yml](../../.github/workflows/ci.yml)
- [ ] [test_self_dast.scm](../../tests/compiler/test_self_dast.scm)
- [ ] [driver.scm](../../src/driver/driver.scm)
- [ ] [c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [pass_manager.scm](../../src/core/pass_manager.scm)
- [ ] [test_compiler.mk](../../mk/test_compiler.mk)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1293-ir-verify-v1-ci-and-cli`

> （`polish-issue` フェーズで詳細化予定）

1. `tests/compiler/test_self_dast.scm` の `(cond-expand (gauche ...))` 依存を Proteus ネイティブ実行へ置換し、`gosh` 抜きでのスモーク実行と `verify_zero_gauche` 準拠を確認する。
2. `driver.scm` / `c_driver.scm`（および `pass_manager.scm`）に `--verify-ir=fast` / `--verify-ir=full` プロファイルオプションを実装し、既存フラグとの整合を整理する。
3. `mk/test_compiler.mk` に `test_ir_verify_fast`（および必要に応じて `test_self_dast_smoke`）を追加し、代表 Scheme / C99 スイートで `--verify-ir=fast` 通過を確認する。
4. `.github/workflows/ci.yml` に SAST / DAST スモーク / `test_pass_vm_tv` / `test_peephole_exhaustive` / `proof_check` / Axiom 全スイート / 軽量 `test_csmith_emi_diff` を組み込み、実行時間・RSS 影響を確認する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] 記載の全 Self-SAST / Self-DAST / Axiom / TV / Peephole / 軽量 EMI スイートが `.github/workflows/ci.yml` の必須ゲートへ編入されること
- [ ] `test_self_dast.scm` が `gosh` 非存在環境で PASS し、`make verify_zero_gauche` がクリーンであること
- [ ] `proteus` と `proteus-cc` の双方で `--verify-ir=fast` および `--verify-ir=full` が動作し、`test_ir_verify_fast` が PASS すること
- [ ] 大型 TU RSS 予算（`#1278`）、`make check_scheme_no_diff`（0 diff）、および `./bootstrap.sh`（`stage2 == stage3`）が PASS すること
