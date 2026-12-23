---
ID: 1202
種別: Feature
優先度: High
ステータス: Closed
---

# [FEAT/ENH] Unify VM Eval Hooks, Library Loader, and Default Fuel Between Native and Wasm Entrypoints (ID: 1202)

## 1. 概要 / Summary
`src/driver/vm_main.scm` と `src/driver/vm_wasm_main.scm` の間で、VM 実行時の評価フック登録・解除処理（`%eval-set-foreign-apply-hook!`, `%eval-set-foreign-export-arg-hook!`, `%eval-set-library-finalize-hook!`, `%eval-set-library-body-eval-hook!`）、トップレベル／ライブラリ本文の `vm-compile-form` → `vm-run` / `eval` フォールバックループ、およびデフォルト fuel 定数（`*vm-default-fuel*` vs `*vm-wasm-default-fuel*`）が二重管理されている。これらを単一正本（SSOT）に統合する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [closed/1000-1499/1194-build-real-proteus-vm-wasm-via-c-and-integrate-playground.md](closed/1000-1499/1194-build-real-proteus-vm-wasm-via-c-and-integrate-playground.md)
  - [closed/1000-1499/1199-unify-wasm-compile-pipeline-and-slim-browser-driver.md](closed/1000-1499/1199-unify-wasm-compile-pipeline-and-slim-browser-driver.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [vm_main.scm](../../src/driver/vm_main.scm)
- [ ] [vm_wasm_main.scm](../../src/driver/vm_wasm_main.scm)
- [ ] [bytecode_vm.scm](../../src/vm/bytecode_vm.scm)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `refactor/1202-unify-vm-eval-hooks`

1. （`polish-issue` フェーズで詳細化）

---

## 5. 完了条件 / Success Criteria (DoD)
- [x] `vm_main.scm` と `vm_wasm_main.scm` のフック設定・解除・評価ループが SSOT 化されていること（`src/vm/bytecode_vm.scm` に `%vm-clear-eval-hooks!`, `%vm-eval-form-with-fallback`, `%vm-install-eval-hooks!` を集約）
- [x] デフォルト fuel の意図的な差異を確認・整理済み（CLI `*vm-default-fuel*` = 50,000,000、ブラウザ保護 `*vm-wasm-default-fuel*` = 100,000 を維持）
- [x] 既存の品質ゲート（`verify_zero_gauche` / `lint_sexpr` 545 / `test_lint_sexpr` 27/27 / `test_bytecode_vm` 4/4 / `test_proteus_vm_wasm_e2e` 7/7）が PASS すること
