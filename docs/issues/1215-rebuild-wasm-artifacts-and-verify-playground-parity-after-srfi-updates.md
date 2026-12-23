---
ID: 1215
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] #1202–#1208 および SRFI 21 本導入後の Wasm32 成果物・Playground アセット再ビルドとパリティ検証 (ID: 1215)

## 1. 概要 / Summary
`site/playground-assets/`（`proteus-vm.wasm`・`proteus-compiler.wasm`・`manifest.json`）は #1201 (`b1670c8`) 以降再生成されていない。その後、#1202〜#1208 の Wasm/VM 側変更に加え、#1173 / #1174 で `lib/core/keyword.scm` と `lib/core/opt_params.scm` が `PROTEUS_KERNEL_LIBS` に追加され（`WASM_STDLIB_SRCS` / `WASM_VM_SRCS` / `WASM_COMPILER_SRCS` へ自動流入）、`reader.scm`・`printer.scm`・`eval.scm`・`010_library.scm`・`020_macro_expander.scm`・`bytecode_compiler.scm` も更新されている。

現 HEAD での `make wasm-stdlib wasm-vm wasm-compiler` 再ビルド、バイナリサイズ回帰確認、`test_wasm_pipeline_parity_e2e`（`< 500 ms` 予算）の再検証、および Playground アセットの再同期を行う。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [closed/1000-1499/1197-unify-wasm-stdlib-tree-shaker-and-playground-compile-parity.md](closed/1000-1499/1197-unify-wasm-stdlib-tree-shaker-and-playground-compile-parity.md)
  - [closed/1000-1499/1198-precompiled-stdlib-wasm-object-and-linker-gc-sections.md](closed/1000-1499/1198-precompiled-stdlib-wasm-object-and-linker-gc-sections.md)
  - [closed/1000-1499/1201-eliminate-wasm-compiler-manual-slicing-via-linker-gc-sections.md](closed/1000-1499/1201-eliminate-wasm-compiler-manual-slicing-via-linker-gc-sections.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [sources.mk](../../mk/sources.mk)
- [ ] [build.mk](../../mk/build.mk)
- [ ] [build_playground_assets.sh](../../scripts/build_playground_assets.sh)
- [ ] [manifest.json](../../site/playground-assets/manifest.json)
- [ ] [proteus-vm.wasm](../../site/playground-assets/proteus-vm.wasm)
- [ ] [proteus-compiler.wasm](../../site/playground-assets/proteus-compiler.wasm)
- [ ] [test_wasm_pipeline_parity_e2e.sh](../../tests/backend/test_wasm_pipeline_parity_e2e.sh)
- [ ] [test_proteus_vm_wasm_e2e.sh](../../tests/backend/test_proteus_vm_wasm_e2e.sh)
- [ ] [test_proteus_compiler_wasm_e2e.sh](../../tests/backend/test_proteus_compiler_wasm_e2e.sh)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1215-rebuild-wasm-artifacts-and-verify-playground-parity`

1. （`/polish-issue` フェーズで詳細化）

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] `make wasm-stdlib wasm-vm wasm-compiler` および `scripts/build_playground_assets.sh` が現 HEAD で成功すること
- [ ] `test_wasm_pipeline_parity_e2e`（`< 500 ms` 予算）・`test_proteus_vm_wasm_e2e`・`test_proteus_compiler_wasm_e2e`・`test_playground_site_e2e` がすべて PASS すること
- [ ] `site/playground-assets/` と `manifest.json` が最新ビルド成果物と同期され、`python3 scripts/verify_pages_site.py` が PASS すること
