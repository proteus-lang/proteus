---
ID: 1477
種別: Feature
優先度: Medium
ステータス: Open (New)
---

# [FEAT/ENH] 内蔵 ELF64 リンカの `.rodata` 参照関数向け 2 段階安全 ICF（Identical Code Folding）拡張 (ID: 1477)

## 1. 概要 / Summary
Issue #1470（Phase 2）の計測において、`stage2_*.o` の `.text.*` セクション全体でバイト一致する重複関数は **3,435 セクション（357 KB）** 存在するが、そのうちローカル `.rodata` セクション参照（`STT_SECTION`）を持つ **3,762 セクション** は安全のため ICF 対象外となっている。

Issue #1476（`.rodata` 文字列リテラル重複排除）の直後に動作する 2 段階安全 ICF を `elf64_builder.scm` へ導入し、ローカル `.rodata` 参照先の内容バイト列（または正規化済みオフセット）を ICF 署名に含めることで、同一のエラー診断文字列や定数を参照するヘルパ関数・クロージャ群も安全に畳み込み、**推定 -100〜145 KB** の追加削減を達成する。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - 前提／関連 Issue: [1470-proteus-boot-phase2-direct-call-dual-entry-and-elf-linker-dedup.md](closed/1000-1499/1470-proteus-boot-phase2-direct-call-dual-entry-and-elf-linker-dedup.md), [1476-elf-linker-rodata-scheme-string-dedup.md](1476-elf-linker-rodata-scheme-string-dedup.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [elf64_builder.scm](../../src/backends/common/elf64_builder.scm)（`elf64-icf-parsed-objects!` のリロケーション署名拡張：正規化済み `.rodata` / `.rodata.proteus_strs` ターゲットの内容・オフセット照合）
- [ ] [test_elf_static_linker.scm](../../tests/backend/test_elf_static_linker.scm) / Phase 2–3 リンカ回帰テスト（異なる `.rodata` 文字列を参照する同形関数を誤統合しない負例テスト含む）

---

## 4. 実装方針 / Implementation Plan
<!-- polish-issue フェーズで詳細化 -->
Target Branch: `feat/1477-elf-linker-two-stage-icf-with-rodata-relocs`

1. TBD

---

## 5. 完了条件 / Success Criteria (DoD)
<!-- polish-issue フェーズで詳細化 -->
- [ ] TBD
