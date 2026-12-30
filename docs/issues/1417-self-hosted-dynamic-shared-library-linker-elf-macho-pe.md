---
ID: 1417
種別: Feature
優先度: Low
ステータス: Open (New)
---

# [FEAT/ENH] 自前動的共有ライブラリリンカ（ELF .so / GOT / PLT・Mach-O .dylib・PE .dll）の Scheme 実装による --target=shared / proteus-cc 脱 gcc/cc 化 (ID: 1417)

## 1. 概要 / Summary
現在、Proteus 内蔵リンカ（`144_backend_x86_elf.scm`）は静的 ELF64 実行ファイルのみに対応しており、`proteus --target=shared`（`driver.scm` L3727–3734）および `proteus-cc` の `-shared` / 動的リンク経路（`c_driver.scm` L2335–2470）はホストの `gcc` / `cc` に依存している。

本 Issue では、まず Linux x86-64 ELF64 共有ライブラリ（`ET_DYN`、`.dynsym`、`.dynstr`、`.gnu.hash` / `.hash`、`.rela.dyn`、`.got` / `.plt`、`.dynamic`、`DT_SONAME`、バージョン・スクリプト）の自前リンクを Scheme で実装し、将来的に Mach-O `.dylib` および PE `.dll` へ拡張することで、共有ライブラリ輸出の脱 `gcc` / `cc` 化を目指す。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - [src/backends/x86_64/144_backend_x86_elf.scm](../../src/backends/x86_64/144_backend_x86_elf.scm)
  - [src/driver/driver.scm](../../src/driver/driver.scm)
  - [src/driver/c_driver.scm](../../src/driver/c_driver.scm)
  - [src/backends/common/export_abi.scm](../../src/backends/common/export_abi.scm)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [src/backends/x86_64/144_backend_x86_elf.scm](../../src/backends/x86_64/144_backend_x86_elf.scm)
- [ ] [src/backends/x86_64/144a_x86_assembler.scm](../../src/backends/x86_64/144a_x86_assembler.scm)
- [ ] [src/driver/driver.scm](../../src/driver/driver.scm)
- [ ] [src/driver/c_driver.scm](../../src/driver/c_driver.scm)
- [ ] [src/backends/common/export_abi.scm](../../src/backends/common/export_abi.scm)
- [ ] [mk/test_compiler.mk](../../mk/test_compiler.mk)

---

## 4. 実装方針 / Implementation Plan
Target Branch: `feat/1417-self-hosted-dynamic-shared-library-linker-elf-macho-pe`

1. （`/polish-issue` にて `ET_DYN` 必要セクション・動的リロケーション・`PT_DYNAMIC` / `PT_LOAD` / `PT_GNU_RELRO` レイアウト、および C99 `-fPIC` / `.so` 連携・セキュリティ要件（RELRO/NX）を詳細設計する。）
2. **Phase 1**: Linux x86-64 `ET_DYN`（`.so`）自前リンカを Scheme で実装し、`proteus --target=shared`（および `proteus-cc -shared` のフリースタンディング経路）からホスト `gcc` / `cc` なしに生成可能にする。
3. **Phase 2/3**: Mach-O `.dylib` および PE `.dll` 動的リンクエミッタを段階的に追加する。

---

## 5. 完了条件 / Success Criteria (DoD)
- [ ] Phase 1 において、ホスト `gcc` / `cc` を遮断した状態で `proteus --target=shared` が有効な ELF64 `.so` を生成し、`dlopen` / Python `ctypes` / C FFI テストで既存 `gcc -shared` 出力と ABI 完全互換であること
- [ ] Phase 2/3 の設計・対応範囲（Mach-O `.dylib`・PE `.dll`）が明確化・検証されていること
- [ ] `./bootstrap.sh`（3 段階不動点 `stage2 == stage3`）・`bash .githooks/pre-commit`・`SKIP_STATIC_GATES=1 make test_fast`（`check_scheme_no_diff`: 0 diff）がすべて PASS すること
