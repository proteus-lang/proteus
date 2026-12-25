---
ID: 1244
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] Gauche 0.9.15 Phase G5: `-fPIC`（`GOTPCREL`）・`-shared` 拡張および `libgauche-0.98.so` / `ext/*.so` 完全ビルド (ID: 1244)

## 1. 概要 / Summary
[DSN-33-47](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md) の Phase G5 として、x86-64 ELF バックエンドにおける `-fPIC`（`R_X86_64_GOTPCREL` / 相対ジャンプテーブル / `PLT32` リロケーション）および `-shared` 共有ライブラリリンクを完全実装し、`libgauche-0.98.so` と `ext/`（`gauche.uvector`, `gauche.process` 等）の動的拡張モジュール全ビルドを達成する。

## 2. トレーサビリティ / Traceability
- 関連設計書: [DSN-33-47](../designs/DSN-33-47-proteus_gauche_c_codebase_compilation_and_cross_bootstrap_architecture.md)
- 前提 Issue: [1243](1243-gauche-phase-g4-boehm-gc-self-compilation.md)

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] `src/backends/x86_64/140a_x86_isel.scm`
- [ ] `src/backends/x86_64/144a_x86_assembler.scm`
- [ ] `src/backends/common/elf64_builder.scm`
- [ ] `src/driver/c_driver.scm`
- [ ] `tests/c99/`（`-fPIC` / `-shared` / `dlopen` 動的ロード回帰テスト）

## 4. 完了条件 / Success Criteria (DoD)
- *(To be finalized in `polish-issue`)*
- [ ] `proteus-cc -fPIC -shared` が外部グローバル参照を含む `libgauche-0.98.so` および `ext/*.so` を生成できること
- [ ] 動的拡張込みの `src/gosh` で `gauche.uvector` / `gauche.process` 等をロード・動作検証できること
