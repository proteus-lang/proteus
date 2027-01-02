---
ID: 1476
種別: Feature
優先度: High
ステータス: Open (New)
---

# [FEAT/ENH] 内蔵 ELF64 リンカにおける `.rodata` Scheme 文字列リテラル（`.L_str_*`）横断重複排除 (ID: 1476)

## 1. 概要 / Summary
`bin/proteus-boot` を構成する 19 モジュール全体で `lea [rip + .L_str_*]` 参照が **25,410 箇所** 存在し、エラーメッセージ・診断タグ・共通識別子などの同一内容の Scheme 文字列リテラル（8B ヒープヘッダ＋UTF-8 バイト列）が複数モジュール間で重複出力されている。

Scheme 文字列リテラルを専用セクション（例: `.rodata.proteus_strs`）へ分離出力し、内蔵 ELF64 リンカ（`elf64_builder.scm`）にて内容バイト列が完全一致するエントリを正規オフセットへ統合・リロケーション再マップすることで、`bin/proteus-boot` の `.rodata` サイズを **推定 -150〜250 KB** 削減する（後続の Issue #1477 2 段階 ICF の基盤にもなる）。

---

## 2. トレーサビリティ / Traceability
- 関連資料:
  - 関連 Issue: [1470-proteus-boot-phase2-direct-call-dual-entry-and-elf-linker-dedup.md](closed/1000-1499/1470-proteus-boot-phase2-direct-call-dual-entry-and-elf-linker-dedup.md), [1477-elf-linker-two-stage-icf-with-rodata-relocs.md](1477-elf-linker-two-stage-icf-with-rodata-relocs.md)

---

## 3. 影響範囲と関連ファイル / Scope and Affected Files
- [ ] [140e_x86_runtime_stubs.scm](../../src/backends/x86_64/140e_x86_runtime_stubs.scm) / [140d_x86_emit.scm](../../src/backends/x86_64/140d_x86_emit.scm)（不変 `.L_str_*` Scheme 文字列リテラルの `.rodata.proteus_strs` セクション分離出力・8B ヘッダ整列保持）
- [ ] [elf64_builder.scm](../../src/backends/common/elf64_builder.scm)（`elf64-dedup-proteus-strs!` による内容一致マージ、参照リロケーション `r_addend` 再マップ、未参照領域コンパクション）
- [ ] テストスイート（クロスモジュール文字列内容一致・`string-set!` 等の可変性／不変性境界検証）

---

## 4. 実装方針 / Implementation Plan
<!-- polish-issue フェーズで詳細化 -->
Target Branch: `feat/1476-elf-linker-rodata-scheme-string-dedup`

1. TBD

---

## 5. 完了条件 / Success Criteria (DoD)
<!-- polish-issue フェーズで詳細化 -->
- [ ] TBD
